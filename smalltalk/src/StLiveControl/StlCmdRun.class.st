"
stlive run [--load DIR]... [--package P]... [--prepare FILE] (--eval EXPR | --file FILE) [--timeout S] [--keep]
[--pharo N] [-- ARGS...]: a one-shot headless run in a FRESH image (main::run_program, init::run_st).

The template image is copied into <state dir>/run-<launcher pid>-<ms>, the VM runs run.st there with the STLIVE_RUN_*
environment, and the program's out.txt / err.txt are passed on as raw bytes. The exit code comes from exit.txt (70
when the image ended without one, with the tail of vm.log), 124 after the timeout (the VM is killed). The work
directory is removed unless --keep or the image ended without a result.
"
Class {
	#name : 'StlCmdRun',
	#superclass : 'StlCommand',
	#instVars : [
		'load',
		'packages',
		'prepare',
		'eval',
		'file',
		'timeout',
		'keep',
		'pharo',
		'programArgs',
		'dir',
		'dirString'
	],
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdRun class >> paths [
	^ #( 'run' )
]

{ #category : 'running' }
StlCmdRun >> run [
	| template image child code |
	Processor activeProcess priority: Processor userBackgroundPriority.
	self parseArguments.
	cli logAs: self logLabel summary: (StlCli short: (eval ifNil: [ file ifNil: [ '' ] ])).
	(eval isNil and: [ file isNil ]) ifTrue: [
		StlError code: 'missing_argument' message: 'Give --eval ''<expression>'' or --file <script.st>.' exit: 2 ].
	template := (cli home template: pharo) ifNil: [
		StlError code: 'not_initialized' message: (self class notInitializedMessage: pharo) exit: 2 ].
	"Ctrl-C ends the Rust CLI wherever it is (its children with it): the copy, the start and the wait can all be
	cancelled here."
	cli connection cancellableDo: [
		self prepareWorkDirectory.
		image := self copyTemplateImage: template image.
		StlFiles writeText: StlHome runSt to: dir / 'run.st'.
		child := self startVm: template vm image: image.
		self checkDeadline: child.
		[ code := self waitFor: child ] ifCurtailed: [ child cancel ] ].
	self report: code
]

{ #category : 'arguments' }
StlCmdRun >> parseArguments [
	| rest |
	load := args paths: '--load'.
	packages := args multiple: '--package'.
	prepare := args path: '--prepare'.
	eval := args option: '--eval'.
	file := args path: '--file'.
	timeout := (args integer: '--timeout') ifNil: [ 300 ].
	keep := args flag: '--keep'.
	pharo := StlLifecycle integerOption: '--pharo' args: args max: 4294967295.
	rest := args rawWords.
	programArgs := #().
	rest ifNotEmpty: [
		rest first = '--' ifFalse: [ StlError usage: 'unexpected argument ''' , rest first , ''' found' ].
		programArgs := rest allButFirst asArray ]
]

{ #category : 'messages' }
StlCmdRun class >> notInitializedMessage: aVersionOrNil [
	"main::not_initialized_message"
	aVersionOrNil ifNil: [
		^ 'No Pharo set up yet. Run `stlive init` once (downloads Pharo and builds the image; `--pharo 13` or `--pharo 14` picks the version), or pass --vm and --image.' ].
	^ 'No Pharo ' , aVersionOrNil printString , ' template yet. Run `stlive init --pharo ' , aVersionOrNil printString
		, '` once (downloads Pharo ' , aVersionOrNil printString , ' and builds the image), or pass --vm and --image.'
]

{ #category : 'work directory' }
StlCmdRun >> prepareWorkDirectory [
	"<state dir>/run-<pid>-<ms>; the state directory gets its .gitignore like every stlive state directory."
	| stateDir stateRef name |
	stateDir := cli stateDir.
	stateRef := (cli absolute: stateDir) asFileReference.
	name := 'run-' , self clientPid , '-' , StlCommandLine unixMillis printString.
	dirString := StlCommandLine join: stateDir with: name.
	dir := stateRef / name.
	[ StlFiles ensureDirectory: stateRef ] on: Error do: [ :e | nil ].
	(stateRef / '.gitignore') exists ifFalse: [
		[ StlFiles writeText: '# created by stlive: local state, never commit' , String lf , '*' , String lf to: stateRef / '.gitignore' ]
			on: Error do: [ :e | nil ] ]
]

{ #category : 'work directory' }
StlCmdRun >> clientPid [
	"std::process::id() of the CLI: the launcher's pid."
	^ (cli envAt: 'STL_CLIENT_PID') ifNil: [ ([ LibC uniqueInstance getpid ] on: Error do: [ :e | 0 ]) printString ]
]

{ #category : 'work directory' }
StlCmdRun >> copyTemplateImage: aTemplateImage [
	"init::instance_image into the work directory; a failure is image_copy_failed (exit 3)."
	| source |
	source := (cli absolute: aTemplateImage) asFileReference.
	^ [ StlLifecycle instanceImage: aTemplateImage dir: dir name: 'run' cli: cli ]
		on: StlError
		do: [ :e | StlError code: 'image_copy_failed' message: e messageText exit: 3 ]
]

{ #category : 'vm' }
StlCmdRun >> environmentFor: aSourcesDir [
	| env |
	env := Dictionary newFrom: (StlProcess childEnvironment: cli env) associations.
	env
		at: 'STLIVE_RUN_DIR' put: dirString;
		at: 'STLIVE_RUN_ARGS' put: (StlJson string: programArgs);
		at: 'STLIVE_RUN_LOAD' put: (StlJson string: (load collect: [ :p | self rustAbsolute: p ]) asArray);
		at: 'STLIVE_RUN_PACKAGES' put: (StlJson string: packages asArray);
		at: 'STLIVE_SOURCES_HASH' put: StlHome sourcesHash.
	aSourcesDir ifNotNil: [ env at: 'STLIVE_SRC' put: aSourcesDir ].
	prepare ifNotNil: [ env at: 'STLIVE_RUN_PREPARE' put: (self rustAbsolute: prepare) ].
	file ifNotNil: [ env at: 'STLIVE_RUN_FILE' put: (self rustAbsolute: file) ].
	eval ifNotNil: [ env at: 'STLIVE_RUN_EXPR' put: eval ].
	^ env
]

{ #category : 'vm' }
StlCmdRun >> rustAbsolute: aPath [
	"platform::absolute of a command-line path: canonical when it exists, else as given."
	^ (StlPosix realpath: (cli absolute: aPath)) ifNil: [ aPath ]
]

{ #category : 'vm' }
StlCmdRun >> sourcesDir [
	"init::write_sources(home).ok()"
	^ [ cli home writeSources ] on: Error do: [ :e | nil ]
]

{ #category : 'vm' }
StlCmdRun >> startVm: aVm image: anImage [
	| env log |
	env := self environmentFor: self sourcesDir.
	log := dir / 'vm.log'.
	StlFiles writeBytes: #[] to: log.
	(StlCommandLine spawnErrorFor: aVm env: (StlProcess childEnvironment: cli env) cwd: cli cwd) ifNotNil: [ :why |
		StlError code: 'spawn_failed' message: 'Cannot start ' , aVm , ': ' , why exit: 3 ].
	^ StlProcess
		start: { aVm. '--headless'. self imageArgument: anImage. 'st'. StlCommandLine join: dirString with: 'run.st'. '--quit' }
		env: env
		cwd: cli cwd
		output: log fullName
]

{ #category : 'vm' }
StlCmdRun >> imageArgument: anImage [
	"The image path as Rust passes it: inside the work directory as the state directory was given."
	^ StlCommandLine join: dirString with: anImage asFileReference basename
]

{ #category : 'vm' }
StlCmdRun >> checkDeadline: aChild [
	"`Instant::now() + Duration::from_secs(timeout)` after the spawn: the Instant's seconds (an i64) overflow for a
	huge timeout, and Rust panics. The VM keeps running and the work directory stays, as there."
	timeout < (1 bitShift: 62) ifTrue: [ ^ self ].
	timeout + StlPosix monotonicSeconds > 16r7FFFFFFFFFFFFFFF ifFalse: [ ^ self ].
	aChild abandon.
	StlLifecycle panic: 'overflow when adding duration to instant' at: 'library/std/src/time.rs:430:33' cli: cli
]

{ #category : 'vm' }
StlCmdRun >> waitFor: aChild [
	"The exit code from exit.txt, or #timedOut after the timeout (the VM is killed)."
	(aChild waitMs: timeout * 1000) ifFalse: [
		aChild kill.
		aChild waitMs: 10000.
		aChild cleanUp.
		^ #timedOut ].
	aChild cleanUp.
	^ self exitCodeFromFile
]

{ #category : 'results' }
StlCmdRun >> exitCodeFromFile [
	"exit.txt trimmed and parsed as an i32, or nil."
	| t |
	t := (StlFiles readText: dir / 'exit.txt') ifNil: [ ^ nil ].
	^ self class parseI32: t stlTrim
]

{ #category : 'results' }
StlCmdRun class >> parseI32: aString [
	"str::parse::<i32>: an optional sign, then digits only."
	| digits n |
	digits := (aString notEmpty and: [ aString first = $+ or: [ aString first = $- ] ])
		ifTrue: [ aString allButFirst ]
		ifFalse: [ aString ].
	(digits notEmpty and: [ digits allSatisfy: [ :c | c between: $0 and: $9 ] ]) ifFalse: [ ^ nil ].
	n := digits asInteger.
	(aString notEmpty and: [ aString first = $- ]) ifTrue: [ n := n negated ].
	(n between: -2147483648 and: 2147483647) ifFalse: [ ^ nil ].
	^ n
]

{ #category : 'results' }
StlCmdRun >> readBytes: aName [
	| f |
	f := dir / aName.
	f isFile ifFalse: [ ^ #[] ].
	^ [ f binaryReadStreamDo: [ :s | s upToEnd ] ] on: Error do: [ :e | #[] ]
]

{ #category : 'results' }
StlCmdRun >> report: aCodeOrTimedOut [
	| timedOut codeFile code connection |
	connection := cli connection.
	timedOut := aCodeOrTimedOut = #timedOut.
	codeFile := timedOut ifTrue: [ self exitCodeFromFile ] ifFalse: [ aCodeOrTimedOut ].
	connection outBytes: (self readBytes: 'out.txt').
	connection errBytes: (self readBytes: 'err.txt').
	(codeFile isNil and: [ timedOut not ]) ifTrue: [ connection errBytes: self endedWithoutResultText utf8Encoded ].
	timedOut ifTrue: [ connection err: 'stlive run: timed out after ' , timeout printString , ' s' ].
	code := timedOut ifTrue: [ 124 ] ifFalse: [ codeFile ifNil: [ 70 ] ].
	cli logDone: code = 0 exit: code extra: (OrderedDictionary new at: 'timed_out' put: timedOut; yourself).
	(keep not and: [ codeFile notNil or: [ timedOut ] ])
		ifTrue: [ StlFiles deleteTree: dir ]
		ifFalse: [ connection err: 'stlive run: work directory kept: ' , dirString ].
	"std::process::exit(code): the shell sees the low 8 bits (256 is 0, -1 is 255); the log keeps the code."
	connection exit: (code bitAnd: 16rFF)
]

{ #category : 'results' }
StlCmdRun >> endedWithoutResultText [
	"The image did not get to write its result: the last 12 non-blank lines of vm.log."
	| log lines |
	log := (StlFiles readText: dir / 'vm.log') ifNil: [ '' ].
	lines := (StlJson rustLines: log) reject: [ :l | l stlTrim isEmpty ].
	^ String streamContents: [ :s |
		s nextPutAll: 'stlive run: the image ended without a result; last lines of ' , (StlCommandLine join: dirString with: 'vm.log') , ':'; lf.
		(lines last: (lines size min: 12)) do: [ :l | s nextPutAll: '  ' , l; lf ] ]
]
