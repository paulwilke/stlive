"
stlive attach --port PORT [--pid PID] [--pharo N]: load the StLive server into an image that already runs another
stlive/pharoctl JSON-line server on PORT, and register it as this instance (Rust: Cmd::Attach, main::attach).
The image's pid comes from --pid, else from lsof (the process listening on PORT).
"
Class {
	#name : 'StlCmdAttach',
	#superclass : 'StlCommand',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdAttach class >> paths [
	^ #( 'attach' )
]

{ #category : 'running' }
StlCmdAttach >> run [
	| port pid pharo target version packages src r info |
	port := StlLifecycle integerOption: '--port' args: args max: 65535.
	pid := (args option: '--pid') ifNotNil: [ :v | self parsePid: v ].
	pharo := StlLifecycle integerOption: '--pharo' args: args max: 4294967295.
	args done.
	port ifNil: [ StlError usage: 'the following required arguments were not provided: --port <PORT>' ].
	target := cli target.
	StlLifecycle quietly: [ StlFiles ensureDirectory: target dir ].
	version := pharo ifNil: [ self askVersion: target port: port ].
	packages := cli home systemPackages: version.
	packages ifNil: [
		^ StlError
			code: 'not_initialized'
			message: 'attach needs the framework package list written by `stlive init` (run it once; it can use your local Pharo with --vm/--image)'
			exit: 2 ].
	src := [ cli home writeSources ] on: Error do: [ :e | ^ StlError code: 'write_failed' message: e messageText asString exit: 1 ].
	r := self
		callOld: target
		port: port
		command: 'eval'
		args: (OrderedDictionary new
			at: 'code' put: (self loadCode: src packages: packages portFile: (target pathString: 'port.json'));
			at: 'timeout' put: 600000;
			yourself)
		timeoutMs: 660000.
	(r isDictionary and: [ (r at: 'ok' ifAbsent: [ nil ]) == true ]) ifFalse: [ ^ cli emit: r exit: 1 ].
	pid := pid ifNil: [ self pidListeningOn: port ].
	pid ifNotNil: [ StlLifecycle quietly: [ StlFiles writeText: pid printString to: (target path: 'pid') ] ].
	info := target portInfo.
	cli emit: (StlLifecycle ok: (OrderedDictionary new
		at: 'attached' put: true;
		at: 'instance' put: target name;
		at: 'port' put: (StlLifecycle port: info);
		at: 'epoch' put: (info isDictionary ifTrue: [ info at: 'epoch' ifAbsent: [ nil ] ] ifFalse: [ nil ]);
		at: 'pid' put: pid;
		at: 'note' put: 'The old server keeps running in the same image on its own port; use `stlive` from now on.';
		yourself))
]

{ #category : 'running' }
StlCmdAttach >> parsePid: aString [
	"An i32 (clap): a separate word starting with '-' is taken for an option."
	StlLifecycle checkedValue: aString for: '--pid'.
	^ (StlLifecycle parseI32: aString) ifNil: [
		StlError usage: 'invalid value ''' , aString , ''' for ''--pid <PID>'': invalid digit found in string' ]
]

{ #category : 'running' }
StlCmdAttach >> callOld: aTarget port: aPort command: aCommand args: aDictionary timeoutMs: ms [
	"One request to the old server through a temporary port file attach-old.port.json. Like Rust's `call`, a
	transport failure ends the command and leaves that file behind."
	| old r |
	old := aTarget withName: 'attach-old'.
	StlLifecycle quietly: [ StlFiles writeText: '{"port":' , aPort printString , '}' to: (old path: 'port.json') ].
	r := cli connection cancellableDo: [
		cli parseResponse: (self oneShotTo: old command: aCommand args: aDictionary timeoutMs: ms) ].
	(old path: 'port.json') ensureDelete.
	^ r
]

{ #category : 'running' }
StlCmdAttach >> oneShotTo: aTarget command: aCommand args: aDictionary timeoutMs: ms [
	"main::try_call over a fresh connection to the port given (not the target's port file): the answer's raw bytes,
	transport failures with Rust's codes."
	| port |
	port := aTarget info at: 'port'.
	^ [ StlWire send: (cli encode: aCommand args: aDictionary) toPort: port timeout: ms / 1000 ]
		on: StlError
		do: [ :e | cli rustTransportError: e target: aTarget port: port timeoutMs: ms ]
]

{ #category : 'running' }
StlCmdAttach >> askVersion: aTarget port: aPort [
	"The running image's Pharo major version (SystemVersion current major), or nil when it does not tell."
	| r value |
	r := [ self
		callOld: aTarget
		port: aPort
		command: 'eval'
		args: (OrderedDictionary new at: 'code' put: 'SystemVersion current major'; yourself)
		timeoutMs: 30000 ] on: StlError do: [ :e |
			((aTarget withName: 'attach-old') path: 'port.json') ensureDelete.
			nil ].
	r isDictionary ifFalse: [ ^ nil ].
	value := r at: 'result' ifAbsent: [ nil ].
	value := value isDictionary ifTrue: [ value at: 'value' ifAbsent: [ nil ] ] ifFalse: [ nil ].
	value := value isDictionary ifTrue: [ value at: 'print' ifAbsent: [ nil ] ] ifFalse: [ nil ].
	value isString ifFalse: [ ^ nil ].
	value := value stlTrim.
	^ (value notEmpty and: [ (value allSatisfy: [ :c | c between: $0 and: $9 ]) and: [ value asInteger <= 4294967295 ] ])
		ifTrue: [ value asInteger ]
		ifFalse: [ nil ]
]

{ #category : 'running' }
StlCmdAttach >> loadCode: srcDir packages: packages portFile: aPortFile [
	| list |
	list := ' ' join: (packages collect: [ :p | '''' , p , '''' ]).
	^ String lf join: {
		'Metacello new baseline: ''StLive''; repository: ''tonel://' , srcDir , '''; onConflictUseIncoming; load.'.
		'(Smalltalk globals at: #StLiveServer) recordSystemPackagesFrom: #(' , list , ').'.
		'(Smalltalk globals at: #StLiveServer) installedHash: ''' , StlHome sourcesHash , '''.'.
		'(Smalltalk globals at: #StLiveServer) current startPortFile: ''' , aPortFile , '''.' }
]

{ #category : 'running' }
StlCmdAttach >> pidListeningOn: aPort [
	"platform::pid_listening_on: the first line of `lsof -ti tcp:PORT -sTCP:LISTEN`."
	| out lines |
	out := StlProcess
		outputOf: { '/bin/sh'. '-c'. 'exec lsof -ti "tcp:$1" -sTCP:LISTEN 2>/dev/null'. 'sh'. aPort printString }
		env: (StlLifecycle callerEnvironment: cli)
		timeoutMs: 30000.
	out ifNil: [ ^ nil ].
	lines := StlJson rustLines: out.
	lines ifEmpty: [ ^ nil ].
	^ StlLifecycle parseI32: lines first stlTrim
]
