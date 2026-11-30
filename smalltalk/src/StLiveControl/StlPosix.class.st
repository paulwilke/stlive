"
The few libc calls the control image needs (uFFI).
"
Class {
	#name : 'StlPosix',
	#superclass : 'Object',
	#package : 'StLiveControl'
}

{ #category : 'files' }
StlPosix class >> chmod: aPath mode: anInteger [
	^ self ffiCall: #( int chmod ( String aPath , int anInteger ) ) library: LibC
]

{ #category : 'files' }
StlPosix class >> clonefile: aSource to: aDestination [
	"macOS clonefile(2) with flags 0: 0 on success, -1 otherwise (the destination must not exist)."
	^ self ffiCall: #( int clonefile ( String aSource , String aDestination , int 0 ) ) library: LibC
]

{ #category : 'files' }
StlPosix class >> symlink: aTarget at: aLinkPath [
	^ self ffiCall: #( int symlink ( String aTarget , String aLinkPath ) ) library: LibC
]

{ #category : 'files' }
StlPosix class >> lchmod: aPath mode: anInteger [
	"macOS only (the mode of a symbolic link itself; Linux links are always 0777)."
	^ self ffiCall: #( int lchmod ( String aPath , int anInteger ) ) library: LibC
]

{ #category : 'processes' }
StlPosix class >> kill: aPid signal: aSignal [
	^ self ffiCall: #( int kill ( int aPid , int aSignal ) ) library: LibC
]

{ #category : 'processes' }
StlPosix class >> pidAlive: aPid [
	"Rust: libc::kill(pid, 0) == 0."
	(aPid isInteger and: [ aPid > 0 ]) ifFalse: [ ^ false ].
	^ (self kill: aPid signal: 0) = 0
]

{ #category : 'processes' }
StlPosix class >> killHard: aPid [
	"SIGKILL, as platform::kill_pid."
	(aPid isInteger and: [ aPid > 0 ]) ifTrue: [ self kill: aPid signal: 9 ]
]

{ #category : 'files' }
StlPosix class >> primRealpath: aPath into: aBuffer [
	^ self ffiCall: #( void * realpath ( String aPath , ByteArray aBuffer ) ) library: LibC
]

{ #category : 'files' }
StlPosix class >> realpath: aPath [
	"The canonical absolute path (symlinks resolved), or nil when the path does not exist: std::fs::canonicalize."
	| buffer result end |
	buffer := ByteArray new: 4097.
	result := self primRealpath: aPath into: buffer.
	result isNull ifTrue: [ ^ nil ].
	end := (buffer indexOf: 0) - 1.
	^ (buffer first: end) utf8Decoded
]

{ #category : 'files' }
StlPosix class >> absolute: aPath [
	"platform::absolute: canonicalized when possible, else as given."
	^ (self realpath: aPath) ifNil: [ aPath ]
]

{ #category : 'errors' }
StlPosix class >> primErrnoLocation [
	^ OSPlatform current isMacOS
		ifTrue: [ self ffiCall: #( void * __error ( ) ) library: LibC ]
		ifFalse: [ self ffiCall: #( void * __errno_location ( ) ) library: LibC ]
]

{ #category : 'errors' }
StlPosix class >> errno [
	"The calling thread's errno. Read it right after the failing call, before any other libc call."
	^ self primErrnoLocation signedLongAt: 1
]

{ #category : 'errors' }
StlPosix class >> strerror: anInteger [
	^ self ffiCall: #( String strerror ( int anInteger ) ) library: LibC
]

{ #category : 'errors' }
StlPosix class >> ioErrorText: anErrno [
	"Display of a std::io::Error from an OS error: '<strerror> (os error N)'."
	^ (self strerror: anErrno) , ' (os error ' , anErrno printString , ')'
]

{ #category : 'errors' }
StlPosix class >> errnoForText: aString [
	"The errno whose strerror text is aString (as a tool such as cp prints it), or nil."
	1 to: 200 do: [ :n | ([ self strerror: n ] on: Error do: [ :e | nil ]) = aString ifTrue: [ ^ n ] ].
	^ nil
]

{ #category : 'files' }
StlPosix class >> primMkdir: aPath mode: anInteger [
	^ self ffiCall: #( int mkdir ( String aPath , int anInteger ) ) library: LibC
]

{ #category : 'files' }
StlPosix class >> mkdir: aPath [
	"mkdir(path, 0777): nil on success, else the errno."
	^ (self primMkdir: aPath mode: 8r777) = 0 ifTrue: [ nil ] ifFalse: [ self errno ]
]

{ #category : 'files' }
StlPosix class >> fopen: aPath mode: aMode [
	^ self ffiCall: #( void * fopen ( String aPath , String aMode ) ) library: LibC
]

{ #category : 'files' }
StlPosix class >> fwrite: aByteArray size: anInteger to: aFile [
	^ self ffiCall: #( size_t fwrite ( ByteArray aByteArray , size_t 1 , size_t anInteger , void * aFile ) ) library: LibC
]

{ #category : 'files' }
StlPosix class >> fclose: aFile [
	^ self ffiCall: #( int fclose ( void * aFile ) ) library: LibC
]

{ #category : 'files' }
StlPosix class >> openErrno: aPath mode: aMode [
	"fopen the path (and close it again): nil when it opens, else the errno. Mode 'r' is O_RDONLY, 'a'
	O_WRONLY|O_CREAT|O_APPEND, 'w' O_WRONLY|O_CREAT|O_TRUNC."
	| f e |
	f := self fopen: aPath mode: aMode.
	f isNull ifTrue: [ e := self errno. ^ e = 0 ifTrue: [ 5 ] ifFalse: [ e ] ].
	self fclose: f.
	^ nil
]

{ #category : 'files' }
StlPosix class >> realpathErrno: aPath [
	"The errno of std::fs::canonicalize, or nil when it succeeds."
	| buffer result e |
	buffer := ByteArray new: 4097.
	result := self primRealpath: aPath into: buffer.
	result isNull ifFalse: [ ^ nil ].
	e := self errno.
	^ e = 0 ifTrue: [ 2 ] ifFalse: [ e ]
]

{ #category : 'files' }
StlPosix class >> primAccess: aPath mode: anInteger [
	^ self ffiCall: #( int access ( String aPath , int anInteger ) ) library: LibC
]

{ #category : 'files' }
StlPosix class >> accessErrno: aPath mode: anInteger [
	"access(2) (R_OK 4, W_OK 2): nil when allowed, else the errno. Unlike open(2) it never blocks (a FIFO)."
	| e |
	(self primAccess: aPath mode: anInteger) = 0 ifTrue: [ ^ nil ].
	e := self errno.
	^ e = 0 ifTrue: [ 5 ] ifFalse: [ e ]
]

{ #category : 'files' }
StlPosix class >> primUnlink: aPath [
	^ self ffiCall: #( int unlink ( String aPath ) ) library: LibC
]

{ #category : 'files' }
StlPosix class >> unlink: aPath [
	"std::fs::remove_file: unlink(2); nil on success, else the errno."
	^ (self primUnlink: aPath) = 0 ifTrue: [ nil ] ifFalse: [ self errno ]
]

{ #category : 'files' }
StlPosix class >> primRename: fromPath to: toPath [
	^ self ffiCall: #( int rename ( String fromPath , String toPath ) ) library: LibC
]

{ #category : 'files' }
StlPosix class >> rename: fromPath to: toPath [
	"std::fs::rename: rename(2); nil on success, else the errno."
	^ (self primRename: fromPath to: toPath) = 0 ifTrue: [ nil ] ifFalse: [ self errno ]
]

{ #category : 'time' }
StlPosix class >> primClockGettime: aClockId into: aBuffer [
	^ self ffiCall: #( int clock_gettime ( int aClockId , ByteArray aBuffer ) ) library: LibC
]

{ #category : 'time' }
StlPosix class >> monotonicSeconds [
	"tv_sec of the clock Rust's Instant reads (CLOCK_UPTIME_RAW on macOS, CLOCK_MONOTONIC elsewhere), or 0."
	| buffer |
	buffer := ByteArray new: 16.
	(self primClockGettime: (OSPlatform current isMacOS ifTrue: [ 8 ] ifFalse: [ 1 ]) into: buffer) = 0 ifFalse: [ ^ 0 ].
	^ buffer signedLongLongAt: 1
]
