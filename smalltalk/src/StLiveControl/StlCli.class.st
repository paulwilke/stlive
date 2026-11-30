"
One command line from a launcher, run the way the Rust CLI (src/main.rs) runs it.

Global options (at every command level before '--', read like clap by StlClap): -i/--instance (env STLIVE_INSTANCE,
default 'default'), --state-dir (STLIVE_DIR), --pretty, --text, --log (STLIVE_LOG), --tag (STLIVE_TAG). Help and
version are clap's texts (StlHelp). Every request to a work image goes over a new connection (StlWire), as in Rust.

The command is a subclass of StlCommand found by its words (`StlCommand lookup:`). Commands talk to work images
through `call:args:timeoutMs:` / `forward:args:timeoutMs:`, print with `emit:` / `finish:`, and fail by signalling
StlError; `run` turns such an error into the JSON error line and the exit code.

Output follows the Rust CLI byte for byte where possible: compact JSON (serde_json's format), --pretty
(to_string_pretty), --text (render_text), and the call log (--log) with the same fields.
"
Class {
	#name : 'StlCli',
	#superclass : 'Object',
	#instVars : [
		'control',
		'connection',
		'args',
		'instance',
		'stateDirArg',
		'stateDir',
		'clap',
		'pretty',
		'text',
		'logPath',
		'tag',
		'logCommand',
		'logSummary',
		'startedMs',
		'skipsFail',
		'home',
		'clapEnv'
	],
	#package : 'StLiveControl'
}

{ #category : 'instance creation' }
StlCli class >> control: aControl connection: aConnection [
	^ self new setControl: aControl connection: aConnection
]

{ #category : 'initialization' }
StlCli >> setControl: aControl connection: aConnection [
	control := aControl.
	connection := aConnection.
	pretty := false.
	text := false.
	skipsFail := false.
	logCommand := ''.
	logSummary := ''
]

{ #category : 'running' }
StlCli >> run [
	"The caller's umask belongs to this request (its process), not to the image: requests run side by side."
	startedMs := Time millisecondClockValue.
	StlFiles umask: self launcherUmask during: [
		[ self parseGlobals.
		self dispatch ]
			on: StlError
			do: [ :e |
				"main::die logs with exit_code_for (1); clap's usage errors end before anything is logged."
				e code = 'usage' ifTrue: [ logPath := nil ].
				self emit: e asResponse exitCode: e exitCode logExit: 1 ].
		connection exitSent ifFalse: [ connection exit: 0 ] ]
]

{ #category : 'accessing' }
StlCli >> control [
	^ control
]

{ #category : 'accessing' }
StlCli >> connection [
	^ connection
]

{ #category : 'accessing' }
StlCli >> env [
	"The launcher's environment."
	^ connection env
]

{ #category : 'accessing' }
StlCli >> envAt: aName [
	"An environment variable of the launcher, nil when unset or empty (for variables the Rust CLI reads that way;
	clap's env = options take an empty value as given: see rawEnvAt:)."
	^ (connection env at: aName ifAbsent: [ nil ]) ifNotNil: [ :v | v isEmpty ifTrue: [ nil ] ifFalse: [ v ] ]
]

{ #category : 'accessing' }
StlCli >> rawEnvAt: aName [
	"An environment variable of the launcher as clap's env = sees it: nil only when unset, an empty value is given;
	a value that is not UTF-8 is given lossily (std::env::var_os; its bytes: connection bytesForPath:)."
	^ self clapEnv at: aName ifAbsent: [ nil ]
]

{ #category : 'accessing' }
StlCli >> clapEnv [
	"The launcher's environment as clap sees it (StlConnection>>clapEnv)."
	^ clapEnv ifNil: [ clapEnv := connection clapEnv ]
]

{ #category : 'accessing' }
StlCli >> cwd [
	^ connection cwd
]

{ #category : 'accessing' }
StlCli >> instance [
	^ instance
]

{ #category : 'accessing' }
StlCli >> pretty [
	^ pretty
]

{ #category : 'accessing' }
StlCli >> text [
	^ text
]

{ #category : 'accessing' }
StlCli >> skipsFail: aBoolean [
	"test run --skips-fail: skipped tests count as failures for the exit code."
	skipsFail := aBoolean
]

{ #category : 'accessing' }
StlCli >> home [
	"The stlive home of this request (templates, sources, state-dirs.txt)."
	^ home ifNil: [ home := StlHome env: self env cwd: self cwd ]
]

{ #category : 'parsing' }
StlCli >> parseGlobals [
	"clap: the environment gives the defaults, the command line (read from left to right by StlClap) the values.
	A variable that is set counts even when empty (STLIVE_INSTANCE= is the instance ''; an empty STLIVE_DIR or
	STLIVE_LOG is a usage error where clap uses it: StlClap>>checkEnv)."
	| words |
	instance := (self rawEnvAt: 'STLIVE_INSTANCE') ifNil: [ 'default' ].
	stateDirArg := self rawEnvAt: 'STLIVE_DIR'.
	logPath := self rawEnvAt: 'STLIVE_LOG'.
	tag := self rawEnvAt: 'STLIVE_TAG'.
	clap := StlClap new.
	"a usage error is printed with the output flags read before it"
	words := connection args.
	[ clap parse: words env: self clapEnv invalidArgs: connection invalidArgs invalidEnv: connection invalidEnv ]
		on: StlError
		do: [ :e | self takeGlobals. e pass ].
	self takeGlobals.
	args := (clap path , clap words) asOrderedCollection
]

{ #category : 'parsing' }
StlCli >> takeGlobals [
	clap globals at: 'instance' ifPresent: [ :v | instance := v ].
	clap globals at: 'state-dir' ifPresent: [ :v | stateDirArg := v ].
	clap globals at: 'log' ifPresent: [ :v | logPath := v ].
	clap globals at: 'tag' ifPresent: [ :v | tag := v ].
	clap globals at: 'pretty' ifPresent: [ :v | pretty := true ].
	clap globals at: 'text' ifPresent: [ :v | text := true ]
]

{ #category : 'parsing' }
StlCli >> launcherUmask [
	"Sent by the launcher as STL_UMASK (octal); new files get the modes they would get from the user's shell."
	| v |
	v := connection env at: 'STL_UMASK' ifAbsent: [ nil ].
	^ (v notNil and: [ v notEmpty and: [ v allSatisfy: [ :c | c between: $0 and: $7 ] ] ])
		ifTrue: [ Integer readFrom: v base: 8 ]
		ifFalse: [ 8r022 ]
]

{ #category : 'paths' }
StlCli >> absolute: aPath [
	"A path of the command line, relative to the launcher's working directory."
	^ (aPath beginsWith: '/')
		ifTrue: [ aPath ]
		ifFalse: [ (self cwd asFileReference resolveString: aPath) fullName ]
]

{ #category : 'paths' }
StlCli >> stateDirCreating: create [
	"main::resolve_state_dir: --state-dir/STLIVE_DIR as given; else the nearest .stlive directory at or above the
	working directory; else <cwd>/.stlive, created when `create` (start)."
	| cur here |
	stateDirArg ifNotNil: [ ^ stateDirArg ].
	stateDir ifNotNil: [ ^ stateDir ].
	"no working directory: Rust's current_dir().unwrap_or(dot) finds nothing and answers ./.stlive (not created)"
	connection cwdMissing ifTrue: [ ^ './.stlive' ].
	cur := self cwd asFileReference.
	[ (cur / '.stlive') isDirectory ifTrue: [ ^ stateDir := (cur / '.stlive') fullName ].
	cur isRoot ] whileFalse: [ cur := cur parent ].
	here := self cwd asFileReference / '.stlive'.
	create ifTrue: [ StlFiles ensureDirectory: here ].
	^ here fullName
]

{ #category : 'paths' }
StlCli >> stateDir [
	^ self stateDirCreating: false
]

{ #category : 'targets' }
StlCli >> target [
	"The instance of -i in the state directory."
	^ self targetNamed: instance
]

{ #category : 'targets' }
StlCli >> targetNamed: aName [
	^ StlTarget name: aName stateDir: self stateDir cwd: self cwd home: self home
]

{ #category : 'dispatch' }
StlCli >> dispatch [
	"clap answers --version and help itself, before the command runs (nothing is logged)."
	| found command |
	clap version ifTrue: [
		connection out: StlClap versionLine.
		^ connection exit: 0 ].
	clap helpKey ifNotNil: [ :key |
		clap helpToStderr ifTrue: [
			connection err: (StlClap helpText: key env: self clapEnv).
			^ connection exit: 2 ].
		connection out: (StlClap helpText: key env: self clapEnv).
		^ connection exit: 0 ].
	found := StlCommand lookup: args.
	found ifNil: [ StlError usage: 'unrecognized subcommand ''' , args first , '''' ].
	command := found key new
		setCli: self
		path: (args first: found value)
		args: (StlArgs on: (args allButFirst: found value)).
	self logAs: command logLabel summary: ''.
	command run
]

{ #category : 'help' }
StlCli >> helpText [
	"clap's general help, as `stlive --help` prints it."
	^ StlClap helpText: '' env: self clapEnv
]

{ #category : 'stdin' }
StlCli >> readStdin [
	^ connection readStdin
]

{ #category : 'stdin' }
StlCli >> codeFrom: aCodeOrNil file: aFileOrNil [
	"main::code_from: the argument, --file PATH, or stdin ('-' in either place, or neither given)."
	(aCodeOrNil notNil and: [ aCodeOrNil ~= '-' ]) ifTrue: [ ^ aCodeOrNil ].
	(aCodeOrNil isNil and: [ aFileOrNil notNil and: [ aFileOrNil ~= '-' ] ]) ifTrue: [ ^ self readFile: aFileOrNil ].
	^ self readStdin
]

{ #category : 'stdin' }
StlCli >> readFile: aPath [
	"fs::read_to_string of a command-line path; bad_file (exit 2) when it cannot be read. The launcher reads it (the
	caller's process and cwd: /dev/stdin, <(...), FIFOs) and gives Rust's io::Error text when it cannot."
	| answer |
	answer := connection readFile: aPath.
	answer isString ifTrue: [ ^ StlError code: 'bad_file' message: aPath , ': ' , answer exit: 2 ].
	^ (StlUtf8 decodeOrNil: answer) ifNil: [ StlError code: 'bad_file' message: aPath , ': stream did not contain valid UTF-8' exit: 2 ]
]

{ #category : 'transport' }
StlCli >> encode: aCommand args: aDictionary [
	^ StlJson bytes: (OrderedDictionary new
		at: 'cmd' put: aCommand;
		at: 'args' put: aDictionary;
		yourself)
]

{ #category : 'transport' }
StlCli >> bytesFrom: aTarget command: aCommand args: aDictionary timeoutMs: ms [
	"The answer of answerFrom:command:args:timeoutMs: without its final LF (one JSON line to pass on)."
	^ self class withoutLf: (self answerFrom: aTarget command: aCommand args: aDictionary timeoutMs: ms)
]

{ #category : 'transport' }
StlCli class >> withoutLf: aByteArray [
	^ (aByteArray notEmpty and: [ aByteArray last = 10 ]) ifTrue: [ aByteArray allButLast ] ifFalse: [ aByteArray ]
]

{ #category : 'transport' }
StlCli >> answerFrom: aTarget command: aCommand args: aDictionary timeoutMs: ms [
	"main::try_call: one request to a work image, the answer as the raw bytes it sent (read_to_end, its final LF
	included: serde_json's error positions count it). Transport failures are signalled as StlError with the Rust
	CLI's codes, messages and exit codes."
	| port |
	port := StlTarget rustPort: aTarget info.
	^ [ StlWire send: (self encode: aCommand args: aDictionary) toPort: port timeout: ms / 1000 ]
		on: StlError
		do: [ :e | self rustTransportError: e target: aTarget port: port timeoutMs: ms ]
]

{ #category : 'transport' }
StlCli >> rustTransportError: anError target: aTarget port: aPort timeoutMs: ms [
	| c |
	c := anError code.
	c = 'unreachable' ifTrue: [
		^ StlError code: 'unreachable'
			message: 'Cannot reach instance ''' , aTarget name , ''' on 127.0.0.1:' , aPort printString , ' ('
				, anError messageText asString , '). It may have exited; run: stlive start'
			exit: 3 ].
	c = 'connection_lost' ifTrue: [
		^ StlError code: 'connection_lost' message: anError messageText asString exit: 3 ].
	c = 'timeout' ifTrue: [
		^ StlError code: 'timeout'
			message: 'No response within ' , (self class durationDebug: ms) , ': the client stopped waiting, the image did not answer. The request may still be running there; `stlive ping` shows whether the image responds.'
			exit: 5 ].
	c = 'empty_response' ifTrue: [
		^ StlError code: 'empty_response' message: 'The image closed the connection without a response' exit: 4 ].
	^ anError pass
]

{ #category : 'transport' }
StlCli class >> durationDebug: ms [
	"Rust's Debug of a Duration made from milliseconds: 45s, 45.5s, 615s."
	| secs frac digits |
	secs := ms // 1000.
	frac := ms \\ 1000.
	frac = 0 ifTrue: [ ^ secs printString , 's' ].
	digits := frac printPaddedWith: $0 to: 3.
	[ digits last = $0 ] whileTrue: [ digits := digits allButLast ].
	^ secs printString , '.' , digits , 's'
]

{ #category : 'transport' }
StlCli >> call: aCommand args: aDictionary timeoutMs: ms [
	"The work image's answer, parsed (ordered maps)."
	^ self callTarget: self target command: aCommand args: aDictionary timeoutMs: ms
]

{ #category : 'transport' }
StlCli >> callTarget: aTarget command: aCommand args: aDictionary timeoutMs: ms [
	| bytes |
	bytes := self answerFrom: aTarget command: aCommand args: aDictionary timeoutMs: ms.
	^ self parseResponse: bytes
]

{ #category : 'transport' }
StlCli >> call: aCommand args: aDictionary timeout: seconds [
	"For StlSave (seconds)."
	^ self call: aCommand args: aDictionary timeoutMs: seconds * 1000
]

{ #category : 'transport' }
StlCli >> forward: aCommand args: aDictionary timeoutMs: ms [
	"The common case of main.rs: one request with read timeout ms, the answer printed, exit code from the answer.
	Without --pretty/--text/--log the answer's bytes go out unchanged."
	| bytes |
	self logAs: aCommand summary: (self class summarize: aCommand args: aDictionary).
	bytes := connection cancellableDo: [ self answerFrom: self target command: aCommand args: aDictionary timeoutMs: ms ].
	^ self finishBytes: bytes
]

{ #category : 'output' }
StlCli >> finishBytes: aByteArray [
	"Print a work image's answer as serde_json::to_string prints it, and exit with its exit code. Parsed only when
	needed: a compact answer that starts with its ok key goes out with STON's escapes rewritten as serde's. The
	answer's final LF is not part of the line (but of the bytes serde parses, for its error positions)."
	| canonical |
	(pretty or: [ text or: [ logPath notNil or: [ skipsFail ] ] ]) ifFalse: [
		canonical := StlJsonParser canonical: (self class withoutLf: aByteArray asByteArray).
		(canonical notNil
			and: [ (canonical beginsWith: '{"ok":' asByteArray)
			and: [ (self bytes: canonical include: '"failed":') not ] ]) ifTrue: [
				connection outLine: canonical.
				^ connection exit: ((self isOk: canonical) ifTrue: [ 0 ] ifFalse: [ 1 ]) ] ].
	^ self finish: (self parseResponse: aByteArray)
]

{ #category : 'transport' }
StlCli >> parseResponse: aByteArray [
	"serde_json::from_slice of a work image's answer: bad_response (exit 4) with serde's message when it is not JSON."
	^ StlJsonParser
		parse: aByteArray asByteArray
		ifError: [ :m | StlError code: 'bad_response' message: 'Response is not valid JSON: ' , m exit: 4 ]
]

{ #category : 'output' }
StlCli >> looksLikeObject: aByteArray [
	"A work image answers one JSON object; anything else takes the parsing path (bad_response, exit 4, as Rust)."
	| last |
	aByteArray isEmpty ifTrue: [ ^ false ].
	last := aByteArray size.
	[ last > 1 and: [ #(10 13 32 9) includes: (aByteArray at: last) ] ] whileTrue: [ last := last - 1 ].
	^ aByteArray first = 123 and: [ (aByteArray at: last) = 125 ]
]

{ #category : 'output' }
StlCli >> isOk: aByteArray [
	"Valid compact JSON whose first key is ok with the value true."
	^ aByteArray size >= 11 and: [ (aByteArray first: 10) = '{"ok":true' asByteArray and: [ #( 44 125 ) includes: (aByteArray at: 11) ] ]
]

{ #category : 'output' }
StlCli >> bytes: aByteArray include: aString [
	"includesSubstring: on a ByteString is a primitive; indexOfSubCollection: on the bytes is a loop in Smalltalk"
	^ aByteArray asString includesSubstring: aString
]

{ #category : 'output' }
StlCli >> exitCodeFor: aResponse [
	"main::exit_code_with: 1 unless ok; a test run with failures (or skips with --skips-fail) is 1 too."
	| result |
	(aResponse isDictionary and: [ (aResponse at: 'ok' ifAbsent: [ nil ]) == true ]) ifFalse: [ ^ 1 ].
	result := aResponse at: 'result' ifAbsent: [ nil ].
	result isDictionary ifFalse: [ ^ 0 ].
	((result at: 'failed' ifAbsent: [ nil ]) ifNotNil: [ :f | f isInteger and: [ f > 0 ] ] ifNil: [ false ]) ifTrue: [ ^ 1 ].
	(skipsFail and: [ (result at: 'skipped' ifAbsent: [ nil ]) ifNotNil: [ :s | s isInteger and: [ s > 0 ] ] ifNil: [ false ] ])
		ifTrue: [ ^ 1 ].
	^ 0
]

{ #category : 'output' }
StlCli >> write: anObject [
	"main::emit_inner: --text, --pretty or compact JSON on stdout."
	text ifTrue: [ ^ connection out: (StlJson textString: anObject) ].
	pretty ifTrue: [ ^ connection out: (StlJson prettyString: anObject) , String lf ].
	connection outLine: (StlJson bytes: anObject)
]

{ #category : 'output' }
StlCli >> emit: aResponse [
	"main::emit: print; a response (with 'ok') is logged with its exit code."
	self write: aResponse.
	(aResponse isDictionary and: [ aResponse includesKey: 'ok' ]) ifTrue: [
		self logResponse: aResponse exit: (self exitCodeFor: aResponse) ]
]

{ #category : 'output' }
StlCli >> finish: aResponse [
	"main::emit followed by std::process::exit(exit_code_for): print, log only a response with 'ok', exit with the
	response's exit code."
	^ self emit: aResponse exit: (self exitCodeFor: aResponse)
]

{ #category : 'output' }
StlCli >> emit: aResponse exit: anInteger [
	"main::emit followed by std::process::exit: print; log only a response with 'ok' (with its own exit code)."
	self emit: aResponse.
	connection exit: anInteger
]

{ #category : 'output' }
StlCli >> finish: aResponse exit: anInteger [
	"testrun::exit_with: print, log with this exit code, exit with it."
	^ self emit: aResponse exitCode: anInteger logExit: anInteger
]

{ #category : 'output' }
StlCli >> emit: aResponse exitCode: anInteger logExit: logExit [
	self write: aResponse.
	self logResponse: aResponse exit: logExit.
	connection exit: anInteger
]

{ #category : 'log' }
StlCli >> logAs: aCommand summary: aSummary [
	"main::set_log: what the call log line will say (the start time stays the request's)."
	logCommand := aCommand.
	logSummary := aSummary
]

{ #category : 'log' }
StlCli >> logDone: ok exit: anInteger extra: aResult [
	"main::log_done (for commands that print no JSON, like run)."
	| resp |
	resp := OrderedDictionary new.
	resp at: 'ok' put: ok; at: 'result' put: aResult.
	ok ifFalse: [
		resp at: 'error' put: (OrderedDictionary new
			at: 'code' put: 'exit';
			at: 'message' put: 'exit code ' , anInteger printString;
			yourself) ].
	self logResponse: resp exit: anInteger
]

{ #category : 'log' }
StlCli >> logResponse: aResponse exit: anInteger [
	"main::write_log: one JSON line per call, written once, by the launcher (as the caller, relative to its cwd:
	--log /dev/stderr works)."
	| path |
	logPath ifNil: [ ^ self ].
	path := logPath.
	logPath := nil.
	[ connection appendLine: (StlJson string: (self logLineFor: aResponse exit: anInteger)) to: path ]
		on: Error
		do: [ :e | nil ]
]

{ #category : 'log' }
StlCli >> logLineFor: aResponse exit: anInteger [
	| r e at pick ok line value |
	at := [ :obj :key | obj isDictionary ifTrue: [ obj at: key ifAbsent: [ nil ] ] ifFalse: [ nil ] ].
	r := at value: aResponse value: 'result'.
	e := at value: aResponse value: 'error'.
	pick := [ :keys |
		| found |
		found := nil.
		keys do: [ :k |
			found ifNil: [
				(at value: r value: k) ifNotNil: [ :v | found := v ].
				found ifNil: [ (at value: e value: k) ifNotNil: [ :v | found := v ] ] ] ].
		found ].
	ok := (at value: aResponse value: 'ok') == true.
	value := at value: r value: 'value'.
	line := OrderedDictionary new.
	line
		at: 'ts' put: self class isoNow;
		at: 'tag' put: tag;
		at: 'instance' put: instance;
		at: 'command' put: logCommand;
		at: 'summary' put: logSummary;
		at: 'duration_ms' put: Time millisecondClockValue - startedMs;
		at: 'output_chars' put: (StlJson string: aResponse) size;
		at: 'ok' put: ok;
		at: 'exit_code' put: anInteger;
		at: 'class' put: ((at value: value value: 'class') ifNil: [ pick value: #('class') ]);
		at: 'selector' put: (pick value: #('selector'));
		at: 'session' put: (pick value: #('session'));
		at: 'mode' put: (pick value: #('mode'));
		at: 'error_code' put: (ok ifTrue: [ nil ] ifFalse: [ pick value: #('code' 'type') ]).
	(logCommand = 'test.run' and: [ ok ]) ifTrue: [
		| groups |
		"as_array(): anything but an array is []"
		groups := at value: r value: 'groups'.
		groups isArray ifFalse: [ groups := #() ].
		line
			at: 'ran' put: (at value: r value: 'ran');
			at: 'passed' put: (at value: r value: 'passed');
			at: 'failed' put: (at value: r value: 'failed');
			at: 'sessions' put: (groups flatCollect: [ :g |
				(at value: g value: 'sessions') in: [ :ss | ss isArray ifTrue: [ ss ] ifFalse: [ #() ] ] ]) asArray;
			at: 'groups' put: (groups collect: [ :g |
				OrderedDictionary new
					at: 'count' put: (at value: g value: 'count');
					at: 'type' put: (at value: g value: 'type');
					at: 'message' put: ((at value: g value: 'message') ifNotNil: [ :m | m isString ifTrue: [ m first: (m size min: 60) ] ifFalse: [ nil ] ]);
					at: 'frame' put: (at value: (at value: g value: 'first_application_frame') value: 'label');
					yourself ]) asArray ].
	^ line
]

{ #category : 'log' }
StlCli class >> isoNow [
	"main::iso_now: UTC with milliseconds, e.g. 2026-10-09T13:05:07.123Z."
	| t |
	t := DateAndTime now asUTC.
	^ String streamContents: [ :s |
		s nextPutAll: (t year printPaddedWith: $0 to: 4); nextPut: $-;
			nextPutAll: (t month printPaddedWith: $0 to: 2); nextPut: $-;
			nextPutAll: (t dayOfMonth printPaddedWith: $0 to: 2); nextPut: $T;
			nextPutAll: (t hour printPaddedWith: $0 to: 2); nextPut: $:;
			nextPutAll: (t minute printPaddedWith: $0 to: 2); nextPut: $:;
			nextPutAll: (t second printPaddedWith: $0 to: 2); nextPut: $.;
			nextPutAll: ((t nanoSecond // 1000000) printPaddedWith: $0 to: 3); nextPut: $Z ]
]

{ #category : 'log' }
StlCli class >> short: aString [
	"main::short / the tail of summarize: whitespace runs to one space, at most 60 characters plus '...'."
	| one |
	one := ' ' join: aString stlWords.
	^ one size > 60 ifTrue: [ (one first: 60) , '...' ] ifFalse: [ one ]
]

{ #category : 'log' }
StlCli class >> summarize: aCommand args: aDictionary [
	"main::summarize: a 60-character summary of a call for the log."
	| at pick textValue |
	at := [ :k | aDictionary isDictionary ifTrue: [ aDictionary at: k ifAbsent: [ nil ] ] ifFalse: [ nil ] ].
	aCommand = 'method.compile' ifTrue: [
		| src first |
		src := (at value: 'source') ifNil: [ '' ].
		src isString ifFalse: [ src := '' ].
		first := (StlJson rustLines: src) ifEmpty: [ '' ] ifNotEmpty: [ :l | l first stlTrim ].
		^ self short: (((at value: 'class') ifNil: [ '?' ]) , ' >> ' , first) ].
	pick := #('code' 'target' 'name' 'class' 'session' 'ref' 'pattern' 'selector' 'package')
		detect: [ :k | (at value: k) isString ]
		ifNone: [ nil ].
	textValue := pick ifNil: [ '' ] ifNotNil: [ :k | at value: k ].
	^ self short: textValue
]
