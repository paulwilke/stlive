"
The long-lived control image: accepts launcher connections (protocol STL1, see StlConnection) on 127.0.0.1, checks
the token from its state file, and runs each command line in its own process (StlCli).

State file <home>/ctl.json: {""port"": .., ""token"": .., ""pid"": ..}. The start script creates <home> with umask 077,
so only the owner can read the token.
"
Class {
	#name : 'StlControl',
	#superclass : 'Object',
	#instVars : [
		'home',
		'listener',
		'port',
		'token',
		'running',
		'acceptor',
		'startedAt',
		'requests',
		'active',
		'activeMutex'
	],
	#classVars : [
		'Current'
	],
	#package : 'StLiveControl'
}

{ #category : 'running' }
StlControl class >> current [
	^ Current
]

{ #category : 'running' }
StlControl class >> startIn: aPath [
	Current ifNotNil: [ :c | c stop ].
	Current := self new.
	Current startIn: aPath.
	^ Current
]

{ #category : 'running' }
StlControl class >> runFromEnvironment [
	"Entry point of the start script."
	| env |
	env := OSEnvironment current.
	^ self startIn: (env at: 'STL_HOME' ifAbsent: [ (FileLocator home / '.stl') fullName ])
]

{ #category : 'running' }
StlControl >> startIn: aPath [
	"Socket waits register external semaphores; the default table (512) runs out at roughly 77-170 open sockets."
	[ Smalltalk vm maxExternalSemaphoresSilently: 16384 ] on: Error do: [ :e | nil ].
	home := aPath asFileReference.
	home ensureCreateDirectory.
	token := self newToken.
	requests := 0.
	active := 0.
	activeMutex := Mutex new.
	startedAt := DateAndTime now.
	listener := Socket newTCP.
	listener listenOn: 0 backlogSize: 128 interface: #[ 127 0 0 1 ].
	port := listener localPort.
	running := true.
	self writeStateFile.
	acceptor := [ self acceptLoop ] newProcess.
	acceptor priority: Processor userInterruptPriority; name: 'stl-acceptor'.
	acceptor resume
]

{ #category : 'running' }
StlControl >> newToken [
	^ (UUID new asString , UUID new asString) reject: [ :c | c = $- ]
]

{ #category : 'running' }
StlControl >> pid [
	^ [ LibC uniqueInstance getpid ] on: Error do: [ :e | 0 ]
]

{ #category : 'running' }
StlControl >> stateFile [
	^ home / 'ctl.json'
]

{ #category : 'running' }
StlControl >> writeStateFile [
	"Written under another name and renamed, so a launcher never reads half a file."
	| tmp |
	tmp := home / ('ctl.json.' , self pid printString , '.tmp').
	tmp ensureDelete.
	tmp writeStreamDo: [ :s |
		s nextPutAll: (STON toJsonString: (OrderedDictionary new
			at: 'port' put: port;
			at: 'token' put: token;
			at: 'pid' put: self pid;
			yourself)) ].
	self stateFile ensureDelete.
	tmp renameTo: self stateFile basename
]

{ #category : 'running' }
StlControl >> acceptLoop [
	"No extra Delay after a timeout: a request arriving then is accepted at once. The short timeout matters: while
	some process computes, the VM may notice a waiting connection only when this loop wakes up and asks."
	[ running and: [ listener isValid ] ] whileTrue: [
		| client |
		client := [ listener waitForAcceptFor: 1 ] on: Error do: [ :e | nil ].
		client ifNotNil: [ self startConnection: client ] ]
]

{ #category : 'running' }
StlControl >> startConnection: aSocket [
	| process |
	process := [ self serve: aSocket ] newProcess.
	process priority: Processor userInterruptPriority; name: 'stl-connection'.
	process resume
]

{ #category : 'running' }
StlControl >> serve: aSocket [
	"Every error ends here: an unhandled error in a forked process would end a headless image."
	| connection |
	connection := StlConnection on: aSocket.
	activeMutex critical: [ active := active + 1 ].
	[ [ connection greet: self pid.
	[ connection readRequestWithToken: token ]
		on: StlError
		do: [ :e |
			connection err: 'stl: ' , e messageText asString , ' (state file ' , self stateFile fullName , ')'.
			connection exit: e exitCode.
			^ self ].
	activeMutex critical: [ requests := requests + 1 ].
	(StlCli control: self connection: connection) run ]
		on: Error
		do: [ :e |
			[ connection exitSent ifFalse: [
				connection err: 'stl: internal error: ' , e class name , ': ' , e messageText asString.
				connection exit: 3 ] ] on: Error do: [ :e2 | nil ] ] ]
		ensure: [
			connection close.
			activeMutex critical: [ active := active - 1 ] ]
]

{ #category : 'status' }
StlControl >> status [
	^ OrderedDictionary new
		at: 'pid' put: self pid;
		at: 'port' put: port;
		at: 'home' put: home fullName;
		at: 'pharo' put: SystemVersion current version;
		at: 'uptime_s' put: (DateAndTime now - startedAt) asSeconds;
		at: 'requests' put: requests;
		at: 'active_connections' put: active;
		yourself
]

{ #category : 'running' }
StlControl >> stop [
	running := false.
	[ listener closeAndDestroy ] on: Error do: [ :e | nil ].
	"Delete the state file only if it is ours: another control image may have written it since."
	[ (self stateFile exists and: [ self stateFile contents includesSubstring: token ]) ifTrue: [ self stateFile ensureDelete ] ]
		on: Error do: [ :e | nil ]
]

{ #category : 'running' }
StlControl >> quitSoon [
	"Called while a launcher waits for its answer: quit after the answer is out."
	self stop.
	[ "let requests in flight finish (at most 10 s); the stop request itself counts as one"
	| deadline |
	deadline := Time millisecondClockValue + 10000.
	[ active > 1 and: [ Time millisecondClockValue < deadline ] ] whileTrue: [ (Delay forMilliseconds: 20) wait ].
	(Delay forMilliseconds: 200) wait.
	Smalltalk snapshot: false andQuit: true ] forkAt: Processor userBackgroundPriority
]

{ #category : 'accessing' }
StlControl >> home [
	^ home
]
