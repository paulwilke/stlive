"
What Rust's std::process::Command does, on top of StlProcess (which gives a child the caller's umask and, on request,
its stderr file): the program is looked up the way Command::spawn looks it up (a name without '/' in the caller's
PATH, else relative to the caller's working directory), and an exit status is shown the way ExitStatus displays it
('exit status: 1', 'signal: 9 (SIGKILL)').
"
Class {
	#name : 'StlCommandLine',
	#superclass : 'Object',
	#package : 'StLiveControl'
}

{ #category : 'lookup' }
StlCommandLine class >> spawnErrorFor: aProgram env: anEnv cwd: aCwd [
	"The io::Error text Command::spawn gives for this program, or nil when it can be started."
	| candidates |
	candidates := (aProgram includes: $/)
		ifTrue: [ { self resolve: aProgram cwd: aCwd } ]
		ifFalse: [
			"an empty PATH entry is the working directory, as for execvp"
			((anEnv at: 'PATH' ifAbsent: [ '/usr/bin:/bin' ]) splitOn: $:)
				collect: [ :dir | self resolve: (dir ifEmpty: [ '.' ]) , '/' , aProgram cwd: aCwd ] ].
	(candidates anySatisfy: [ :f | f isFile and: [ f isExecutable ] ]) ifTrue: [ ^ nil ].
	(candidates anySatisfy: [ :f | f exists ]) ifTrue: [ ^ 'Permission denied (os error 13)' ].
	^ 'No such file or directory (os error 2)'
]

{ #category : 'lookup' }
StlCommandLine class >> resolve: aPath cwd: aCwd [
	^ (aPath beginsWith: '/')
		ifTrue: [ aPath asFileReference ]
		ifFalse: [ aCwd asFileReference resolveString: aPath ]
]

{ #category : 'status' }
StlCommandLine class >> statusText: aCode [
	"ExitStatus's Display. The shell reports a signal as 128+n, so a real exit code above 128 reads as a signal."
	| signal |
	(aCode notNil and: [ aCode > 128 and: [ aCode < 160 ] ]) ifFalse: [ ^ 'exit status: ' , aCode printString ].
	signal := aCode - 128.
	^ 'signal: ' , signal printString , (self signalNames at: signal ifPresent: [ :n | ' (' , n , ')' ] ifAbsent: [ '' ])
]

{ #category : 'status' }
StlCommandLine class >> signalNames [
	^ Dictionary new
		at: 1 put: 'SIGHUP'; at: 2 put: 'SIGINT'; at: 3 put: 'SIGQUIT'; at: 4 put: 'SIGILL';
		at: 5 put: 'SIGTRAP'; at: 6 put: 'SIGABRT'; at: 8 put: 'SIGFPE'; at: 9 put: 'SIGKILL';
		at: 10 put: 'SIGBUS'; at: 11 put: 'SIGSEGV'; at: 13 put: 'SIGPIPE'; at: 14 put: 'SIGALRM';
		at: 15 put: 'SIGTERM';
		yourself
]

{ #category : 'paths' }
StlCommandLine class >> join: aPath with: aName [
	"Path::join for display: no second '/' when the path already ends with one."
	^ (aPath isEmpty or: [ aPath endsWith: '/' ])
		ifTrue: [ aPath , aName ]
		ifFalse: [ aPath , '/' , aName ]
]

{ #category : 'paths' }
StlCommandLine class >> unixMillis [
	"SystemTime::now since UNIX_EPOCH in milliseconds."
	^ (DateAndTime now asUTC - (DateAndTime year: 1970 month: 1 day: 1 hour: 0 minute: 0 second: 0 offset: Duration zero)) asMilliSeconds
]
