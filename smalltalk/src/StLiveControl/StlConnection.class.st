"
One launcher connection, protocol STL1.

Request (launcher -> image): NUL-terminated records, the first is 'STL1', an empty record ends the request.
	t<token>  a<argument>  d<working directory>  e<NAME=VALUE>   (bytes; decoded per kind as the Rust CLI does)
	          an empty 'd' record: the caller has no working directory (it was removed; see cwdMissing)
Response (image -> launcher): one record per line, the first byte says what it is.
	g<pid>   greeting, sent at once on accept (before the request)
	o<text>  stdout line          p<text>  stdout without newline
	e<text>  stderr line          E<text>  stderr without newline
	i        the image wants stdin: the launcher answers '<byte count>' LF <bytes>
	r<hex>   the image wants the file at this path (hex of its bytes; relative to the caller's cwd), read by the
	         launcher: it answers '<byte count>' LF <bytes>, or '!' <io::Error text, e.g. 'Permission denied (os error 13)'> LF
	l<hex> <line>   append the line to this file (call log): create_dir_all of the parent, append, errors ignored
	x <n>    exit code; the last record
	h        the command handles SIGINT/SIGTERM itself (announceInterrupts)
The launcher may send 'c' LF at any time to cancel (Ctrl-C). After an 'h' it forwards SIGINT and SIGTERM instead as
'C<signal number>' LF and keeps reading until the exit code (StlInterrupt in the request's process). A launcher that half-closes its side after the request
is fine: the end of input is not read as a cancel.
"
Class {
	#name : 'StlConnection',
	#superclass : 'Object',
	#classVars : [
		'LfMap'
	],
	#instVars : [
		'socket',
		'stream',
		'args',
		'cwd',
		'env',
		'token',
		'writeMutex',
		'exitSent',
		'inputEnded',
		'interruptible',
		'rawPaths',
		'invalidArgs',
		'invalidEnv',
		'cwdMissing'
	],
	#package : 'StLiveControl'
}

{ #category : 'instance creation' }
StlConnection class >> on: aSocket [
	^ self new setSocket: aSocket
]

{ #category : 'initialization' }
StlConnection >> setSocket: aSocket [
	socket := aSocket.
	stream := SocketStream on: aSocket.
	stream binary; timeout: 86400; autoFlush: false.
	writeMutex := Mutex new.
	args := OrderedCollection new.
	env := Dictionary new.
	invalidEnv := Dictionary new.
	invalidArgs := Set new.
	rawPaths := Dictionary new.
	cwd := FileSystem workingDirectory fullName.
	exitSent := false
]

{ #category : 'accessing' }
StlConnection >> args [
	"The arguments; one that is not UTF-8 is here lossily (its position is in invalidArgs, its bytes in rawPaths)."
	^ args
]

{ #category : 'accessing' }
StlConnection >> invalidArgs [
	"The positions (1-based) of the arguments that are not UTF-8. clap rejects such a word only where it parses it as
	a String (StlClap); a PathBuf value takes its bytes."
	^ invalidArgs
]

{ #category : 'accessing' }
StlConnection >> clapEnv [
	"The environment as clap's `env =` sees it (std::env::var_os): also the variables whose value is not UTF-8, lossily
	(their names are the keys of invalidEnv, their bytes in rawPaths). `env` is std::env::var's view: without those."
	| all |
	invalidEnv isEmpty ifTrue: [ ^ env ].
	all := env copy.
	invalidEnv keysAndValuesDo: [ :k :v | all at: k put: v ].
	^ all
]

{ #category : 'accessing' }
StlConnection >> invalidEnv [
	"The variables whose value is not UTF-8: name -> lossy value."
	^ invalidEnv
]

{ #category : 'accessing' }
StlConnection >> bytesForPath: aString [
	"The bytes of a path as the caller gave it: a path argument or variable that was not UTF-8 is shown lossily
	(Rust's Path::display) but opened with its original bytes (Rust's PathBuf from an OsString)."
	^ rawPaths at: aString ifAbsent: [ aString utf8Encoded ]
]

{ #category : 'accessing' }
StlConnection >> cwd [
	^ cwd
]

{ #category : 'accessing' }
StlConnection >> cwdMissing [
	"true when the launcher had no working directory (an empty 'd' record: it was removed). cwd is then a directory
	that never exists, so a relative path fails as it does in the Rust CLI (ENOENT); where Rust shows a path built
	from current_dir().unwrap_or(...) the callers ask this."
	^ cwdMissing == true
]

{ #category : 'accessing' }
StlConnection class >> missingCwd [
	"Stands for a removed working directory: under / and never created (only root could)."
	^ '/.stl-no-working-directory'
]

{ #category : 'accessing' }
StlConnection >> env [
	^ env
]

{ #category : 'accessing' }
StlConnection >> token [
	^ token
]

{ #category : 'accessing' }
StlConnection >> exitSent [
	^ exitSent
]

{ #category : 'accessing' }
StlConnection >> inputEnded [
	"true once a cancellableDo: watcher saw the end of the launcher's input (or a read error): the launcher is gone
	(both launchers keep their side open until they exit). Long-running loops (changes watch) stop on it."
	^ inputEnded == true
]

{ #category : 'reading' }
StlConnection >> nextRecord [
	"The raw bytes of the next record. No length limit: an inline eval may be longer than SocketStream's default of
	100 000 bytes."
	^ (stream upTo: 0 limit: nil) asByteArray
]

{ #category : 'reading' }
StlConnection >> nextRecordMax: maxBytes [
	"A record before authentication: short, and read with a short timeout."
	| out b |
	out := WriteStream on: (ByteArray new: 64).
	[ (b := stream next) ifNil: [ ^ StlError code: 'protocol' message: 'connection closed during the request' exit: 3 ].
	b = 0 ] whileFalse: [
		out nextPut: b.
		out position > maxBytes ifTrue: [ ^ StlError code: 'protocol' message: 'record too long before authentication' exit: 3 ] ].
	^ out contents asString
]

{ #category : 'reading' }
StlConnection >> readRequestWithToken: expectedToken [
	"The token must be the second record. Until it is checked, records are capped and the timeout is short, so a
	client without the token can neither fill memory nor hold the connection for long."
	| version record |
	stream timeout: 5.
	version := self nextRecordMax: 16.
	version = 'STL1' ifFalse: [ ^ StlError code: 'protocol' message: 'unknown launcher protocol ' , version printString exit: 3 ].
	record := self nextRecordMax: 256.
	(record notEmpty and: [ record first = $t and: [ self constantTimeEqual: record allButFirst to: expectedToken ] ])
		ifFalse: [ ^ StlError code: 'auth' message: 'wrong or missing token for this control image' exit: 2 ].
	token := record allButFirst.
	stream timeout: 86400.
	[ (record := self nextRecord) isEmpty ] whileFalse: [
		| tag body |
		tag := Character value: record first.
		body := record allButFirst.
		tag = $a ifTrue: [ self addArgument: body ].
		tag = $d ifTrue: [
			(body isEmpty or: [ body first ~= 47 "$/" ])
				ifTrue: [ "none, or not absolute (bash in a removed directory says '.')"
					cwdMissing := true. cwd := self class missingCwd ]
				ifFalse: [ cwd := (StlUtf8 decodeOrNil: body) ifNil: [ self lossyPath: body ] ] ].
		tag = $e ifTrue: [ self addVariable: body ] ]
]

{ #category : 'reading' }
StlConnection >> addArgument: aByteArray [
	"An argument that is not UTF-8 is kept lossily and marked: StlClap decides, from the option or positional it is
	the value of, whether it is a String (a usage error where clap parses it) or a PathBuf (its bytes, kept here;
	also the part after '=' for --name=value)."
	| s |
	s := StlUtf8 decodeOrNil: aByteArray.
	s ifNotNil: [ ^ args add: s ].
	s := StlUtf8 decodeLossy: aByteArray.
	args add: s.
	invalidArgs add: args size.
	rawPaths at: s put: aByteArray.
	((s beginsWith: '-') and: [ s includes: $= ]) ifTrue: [
		rawPaths at: (s copyAfter: $=) put: (aByteArray allButFirst: (aByteArray indexOf: 61)) ]
]

{ #category : 'reading' }
StlConnection >> addVariable: aByteArray [
	"NAME=VALUE. Like std::env::var, a variable that is not UTF-8 is unset for the commands (env). clap's env defaults
	(clapEnv, std::env::var_os) see it: they take a PathBuf value as bytes and reject a String one where they use it
	(StlClap>>checkEnv)."
	| i name value |
	i := aByteArray indexOf: 61.
	i > 1 ifFalse: [ ^ self ].
	name := (StlUtf8 decodeOrNil: (aByteArray first: i - 1)) ifNil: [ ^ self ].
	value := StlUtf8 decodeOrNil: (aByteArray allButFirst: i).
	value ifNotNil: [ ^ env at: name put: value ].
	invalidEnv at: name put: (self lossyPath: (aByteArray allButFirst: i))
]

{ #category : 'reading' }
StlConnection >> lossyPath: aByteArray [
	| s |
	s := StlUtf8 decodeLossy: aByteArray.
	rawPaths at: s put: aByteArray.
	^ s
]

{ #category : 'reading' }
StlConnection >> readStdin [
	"Ask the launcher for its standard input (only commands that need it do)."
	"Rust's read_stdin ignores read_to_string's error: stdin that is not UTF-8 gives empty code. A BOM is kept."
	| answer |
	answer := self request: $i bytes: #[].
	^ (StlUtf8 decodeOrNil: answer) ifNil: [ '' ]
]

{ #category : 'reading' }
StlConnection >> readFile: aPath [
	"The bytes of the file the caller named, read by the launcher (in the caller's process and cwd, so /dev/stdin,
	/dev/fd/N and FIFOs work and only the launcher waits), or the io::Error text (a String) when it cannot be read."
	^ self request: $r bytes: (self hex: (self bytesForPath: aPath))
]

{ #category : 'writing' }
StlConnection >> appendLine: aString to: aPath [
	"main::write_log's file part, done by the launcher (as the caller, in its cwd: --log /dev/stderr works)."
	writeMutex critical: [
		self record: $l bytes: (self hex: (self bytesForPath: aPath)) , #[ 32 ] , aString utf8Encoded.
		stream flush ]
]

{ #category : 'reading' }
StlConnection >> hex: aByteArray [
	^ (String new: aByteArray size * 2 streamContents: [ :s |
		aByteArray do: [ :b | s nextPut: ('0123456789abcdef' at: b // 16 + 1); nextPut: ('0123456789abcdef' at: b \\ 16 + 1) ] ]) asByteArray
]

{ #category : 'reading' }
StlConnection >> request: aCharacter bytes: aByteArray [
	"Ask the launcher for data: it answers '<byte count>' LF <bytes> (a ByteArray) or '!' <text> LF (a String)."
	| header bytes |
	writeMutex critical: [
		self record: aCharacter bytes: aByteArray.
		stream flush ].
	header := (stream upTo: 10 limit: nil) asString.
	(header isEmpty or: [ header = 'c' ]) ifTrue: [ ^ self launcherGone ].
	header first = $! ifTrue: [ ^ StlUtf8 decodeLossy: header allButFirst asByteArray ].
	header := header trimBoth.
	header isAllDigits ifFalse: [ ^ StlError code: 'protocol' message: 'bad answer header ' , header printString exit: 3 ].
	bytes := (stream next: header asInteger) asByteArray.
	bytes size = header asInteger ifFalse: [ ^ StlError code: 'protocol' message: 'answer ended early' exit: 3 ].
	^ bytes
]

{ #category : 'cancelling' }
StlConnection >> launcherGone [
	"The launcher sent its cancel ('c', Ctrl-C) or closed the connection while we waited for its data: it is gone, so
	nothing more is printed or logged (the Rust CLI dies from the signal). Ensure blocks run."
	exitSent := true.
	inputEnded := true.
	Processor activeProcess terminate
]

{ #category : 'reading' }
StlConnection >> constantTimeEqual: aString to: otherString [
	| a b diff |
	a := aString asByteArray.
	b := otherString asByteArray.
	diff := a size bitXor: b size.
	1 to: (a size min: b size) do: [ :i | diff := diff bitOr: ((a at: i) bitXor: (b at: i)) ].
	^ diff = 0
]

{ #category : 'cancelling' }
StlConnection >> announceInterrupts [
	"From now on this request handles SIGINT/SIGTERM itself: the launcher forwards them ('C<n>') and waits for the
	exit code, and cancellableDo: signals an StlInterrupt in the request's process (Rust: signal_hook)."
	interruptible := true.
	writeMutex critical: [
		self record: $h bytes: #[].
		stream flush ]
]

{ #category : 'cancelling' }
StlConnection >> cancellableDo: aBlock [
	"Run aBlock (which waits for work images); a 'c' from the launcher (Ctrl-C) terminates it, and its ensure blocks
	close the sockets it opened. After announceInterrupts a 'C<n>' signals an StlInterrupt in it instead. The end of
	the launcher's input is not a cancel: a client may half-close after its request. A launcher that is gone without
	a 'c' is noticed when the answer cannot be written."
	| worker watcher cancelled |
	worker := Processor activeProcess.
	cancelled := false.
	watcher := [
		[ | b done |
		done := false.
		[ done ] whileFalse: [
			b := self nextInputByte.
			b ifNil: [ inputEnded := true. done := true ].
			b = 99 ifTrue: [
				done := true.
				cancelled := true.
				exitSent := true.
				worker terminate ].
			b = 67 ifTrue: [
				| n |
				n := self readSignalNumber.
				interruptible == true
					ifTrue: [ worker isTerminated ifFalse: [ worker signalException: (StlInterrupt signalNumber: n) ] ]
					ifFalse: [
						done := true.
						cancelled := true.
						exitSent := true.
						worker terminate ] ] ] ] on: Error do: [ :e | inputEnded := true ] ] newProcess.
	watcher priority: Processor userInterruptPriority; name: 'stl-cancel-watch'.
	watcher resume.
	^ aBlock ensure: [ cancelled ifFalse: [ watcher terminate ] ]
]

{ #category : 'cancelling' }
StlConnection >> nextInputByte [
	"The launcher's next byte, nil at the end of its input. The stream's read timeout (24 h) is not the end of the
	input: a launcher may wait longer than that (changes watch runs until it is interrupted), so the read goes on."
	^ [ stream next ] on: ConnectionTimedOut do: [ :e | e retry ]
]

{ #category : 'cancelling' }
StlConnection >> cancelWhileReading [
	"A 'c' (Ctrl-C) or the end of the connection where the launcher's answer was expected: the launcher is gone, as
	the Rust CLI killed by the signal is. The request ends here without output or a log line."
	exitSent := true.
	Processor activeProcess terminate
]

{ #category : 'cancelling' }
StlConnection >> readSignalNumber [
	"The digits after 'C', up to LF."
	| n b |
	n := 0.
	[ (b := stream next) notNil and: [ b ~= 10 ] ] whileTrue: [
		(b between: 48 and: 57) ifTrue: [ n := n * 10 + (b - 48) ] ].
	^ n
]

{ #category : 'writing' }
StlConnection class >> indexOfLf: aByteArray startingAt: anIndex [
	"The index of the next LF (10) in aByteArray from anIndex on, 0 when there is none: a primitive
	(findFirstInString:inSet:startingAt:), where ByteArray>>indexOf:startingAt: is a loop in Smalltalk (90 µs for a
	6 KB answer)."
	^ ByteString findFirstInString: aByteArray inSet: (LfMap ifNil: [ LfMap := (ByteArray new: 256) at: 11 put: 1; yourself ]) startingAt: anIndex
]

{ #category : 'writing' }
StlConnection >> record: aCharacter bytes: aByteArray [
	"Caller holds writeMutex. A record never contains LF: callers split text into lines first."
	stream nextPut: aCharacter asInteger; nextPutAll: aByteArray; nextPut: 10
]

{ #category : 'writing' }
StlConnection >> emit: lineTag partial: partialTag text: aString [
	| start i |
	start := 1.
	[ (i := aString indexOf: Character lf startingAt: start) > 0 ] whileTrue: [
		self record: lineTag bytes: (aString copyFrom: start to: i - 1) utf8Encoded.
		start := i + 1 ].
	start <= aString size ifTrue: [ self record: partialTag bytes: (aString copyFrom: start to: aString size) utf8Encoded ]
]

{ #category : 'writing' }
StlConnection >> greet: aPid [
	"First line on every connection: 'g<pid>'. The launcher compares it with the pid in ctl.json before it sends the
	token, so a stale state file whose port now belongs to another program does not get the token or the code."
	writeMutex critical: [
		self record: $g bytes: aPid printString asByteArray.
		stream flush ]
]

{ #category : 'writing' }
StlConnection >> out: aString [
	writeMutex critical: [
		self emit: $o partial: $p text: aString.
		stream flush ]
]

{ #category : 'writing' }
StlConnection >> err: aString [
	"A message line for stderr: it always ends with a newline."
	writeMutex critical: [
		self emit: $e partial: $e text: aString.
		stream flush ]
]

{ #category : 'writing' }
StlConnection >> outLine: aByteArray [
	"A line that is already UTF-8, e.g. a work image's JSON answer, passed on without decoding it."
	(self class indexOfLf: aByteArray startingAt: 1) > 0 ifTrue: [ ^ self rawBytes: aByteArray , #[ 10 ] line: $o partial: $p ].
	writeMutex critical: [
		self record: $o bytes: aByteArray.
		stream flush ]
]

{ #category : 'writing' }
StlConnection >> outBytes: aByteArray [
	"Raw bytes for stdout, exactly as given (any encoding, with or without a final newline): Rust write_all."
	self rawBytes: aByteArray line: $o partial: $p
]

{ #category : 'writing' }
StlConnection >> errBytes: aByteArray [
	"Raw bytes for stderr, exactly as given."
	self rawBytes: aByteArray line: $e partial: $E
]

{ #category : 'writing' }
StlConnection >> rawBytes: aByteArray line: lineTag partial: partialTag [
	| start i |
	aByteArray isEmpty ifTrue: [ ^ self ].
	writeMutex critical: [
		start := 1.
		[ (i := self class indexOfLf: aByteArray startingAt: start) > 0 ] whileTrue: [
			self record: lineTag bytes: (aByteArray copyFrom: start to: i - 1).
			start := i + 1 ].
		start <= aByteArray size ifTrue: [ self record: partialTag bytes: (aByteArray copyFrom: start to: aByteArray size) ].
		stream flush ]
]

{ #category : 'writing' }
StlConnection >> exit: anInteger [
	exitSent ifTrue: [ ^ self ].
	exitSent := true.
	writeMutex critical: [
		self record: $x bytes: (' ' , anInteger printString) asByteArray.
		stream flush ]
]

{ #category : 'closing' }
StlConnection >> close [
	[ stream close ] on: Error do: [ :e | nil ].
	[ socket closeAndDestroy ] on: Error do: [ :e | nil ]
]
