"
File operations with the semantics of Rust's std::fs, as the Rust CLI uses them.

The control image itself runs with umask 077 (its token file must stay private). Files it creates for the user get the
modes the user's own umask would give them: the launcher sends it (STL_UMASK) and StlCli runs the request inside
`umask:during:`; new files are chmod-ed to 0666 & ~umask, new folders to 0777 & ~umask. The umask is a dynamic
variable (StlUmask) of the request's process, since requests run side by side; a process forked by a request
starts with the default 022 and must be handed the value.
"
Class {
	#name : 'StlFiles',
	#superclass : 'Object',
	#package : 'StLiveControl'
}

{ #category : 'umask' }
StlFiles class >> umask [
	"The umask of the request running in the active process (022 outside a request)."
	^ StlUmask value
]

{ #category : 'umask' }
StlFiles class >> umask: anInteger during: aBlock [
	"Run aBlock (a whole request) with anInteger as its umask; other processes keep theirs."
	^ StlUmask value: anInteger during: aBlock
]

{ #category : 'writing' }
StlFiles class >> writeText: aString to: aFileReference [
	"fs::write with UTF-8 text."
	^ self writeBytes: aString utf8Encoded to: aFileReference
]

{ #category : 'writing' }
StlFiles class >> writeBytes: aByteArray to: aFileReference [
	"fs::write: create or truncate in place (an existing file keeps its mode). The parent must exist. A file that
	cannot be opened is an StlError (code io) with the io::Error text of the open."
	| created stream |
	created := aFileReference exists not.
	stream := [ (File named: aFileReference fullName) openForWrite ] on: Error do: [ :e |
		^ StlError code: 'io' message: ((self writeErrorText: aFileReference) ifNil: [ e messageText ]) exit: 1 ].
	[ stream truncate.
	stream nextPutAll: aByteArray ] ensure: [ stream close ].
	created ifTrue: [ StlPosix chmod: aFileReference fullName mode: (8r666 bitAnd: self umask bitInvert) ]
]

{ #category : 'writing' }
StlFiles class >> appendLine: aString to: aFileReference [
	"OpenOptions::new().append(true).create(true) + writeln!: O_APPEND (fopen 'a'), so every write lands at the
	current end even while other processes append to the same file (a shared --log, a work image's log)."
	| created bytes file |
	created := aFileReference exists not.
	bytes := (aString , String lf) utf8Encoded.
	file := StlPosix fopen: aFileReference fullName mode: 'a'.
	file isNull ifTrue: [ ^ StlError code: 'io' message: (StlPosix ioErrorText: StlPosix errno) exit: 1 ].
	[ StlPosix fwrite: bytes size: bytes size to: file ] ensure: [ StlPosix fclose: file ].
	created ifTrue: [ StlPosix chmod: aFileReference fullName mode: (8r666 bitAnd: self umask bitInvert) ]
]

{ #category : 'directories' }
StlFiles class >> ensureDirectory: aFileReference [
	"fs::create_dir_all: missing folders get 0777 & ~umask."
	| missing |
	missing := OrderedCollection new.
	(self createDirAll: aFileReference fullName created: missing) ifNotNil: [ :errno |
		^ StlError code: 'io' message: (StlPosix ioErrorText: errno) exit: 1 ].
	missing do: [ :each |
		StlPosix chmod: each mode: (8r777 bitAnd: self umask bitInvert) ]
]

{ #category : 'directories' }
StlFiles class >> createDirAll: aPath created: aCollection [
	"std::fs::create_dir_all with mkdir(2): nil, or the errno it fails with (a regular file in the way is EEXIST,
	a file as a parent ENOTDIR, ...). The folders it made are added to aCollection, outermost first."
	| errno parent |
	aPath isEmpty ifTrue: [ ^ nil ].
	errno := StlPosix mkdir: aPath.
	errno ifNil: [ aCollection add: aPath. ^ nil ].
	errno = 2 ifFalse: [ ^ aPath asFileReference isDirectory ifTrue: [ nil ] ifFalse: [ errno ] ].
	parent := aPath asFileReference parent fullName.
	parent = aPath ifTrue: [ ^ errno ].
	(self createDirAll: parent created: aCollection) ifNotNil: [ :e | ^ e ].
	errno := StlPosix mkdir: aPath.
	errno ifNil: [ aCollection add: aPath. ^ nil ].
	^ aPath asFileReference isDirectory ifTrue: [ nil ] ifFalse: [ errno ]
]

{ #category : 'reading' }
StlFiles class >> readText: aFileReference [
	"fs::read_to_string: the text, or nil when the file is missing or not UTF-8."
	aFileReference isFile ifFalse: [ ^ nil ].
	^ [ StlUtf8 decode: (aFileReference binaryReadStreamDo: [ :s | s upToEnd ]) ] on: Error do: [ :e | nil ]
]

{ #category : 'copying' }
StlFiles class >> copy: source to: destination [
	"fs::copy: the destination gets the source's permission bits. On macOS first clonefile(2) directly (APFS, about a
	millisecond, as Rust's fclonefileat); otherwise, and elsewhere as a reflink when the file system can, through cp,
	which is much faster than copying the bytes through the image. cp runs in the background (a byte copy to another file system can take seconds; the image keeps serving meanwhile). A failure
	is signalled with Rust's io::Error text (code copy_failed). Answers true."
	| flags result |
	(StlPosix accessErrno: source fullName mode: 4) ifNotNil: [ :errno |
		^ StlError code: 'copy_failed' message: (StlPosix ioErrorText: errno) exit: 1 ].
	source isFile ifFalse: [
		^ StlError code: 'copy_failed' message: 'the source path is neither a regular file nor a symlink to a regular file' exit: 1 ].
	"macOS: clonefile(2) directly, as Rust's fs::copy does (fclonefileat); a millisecond instead of a cp process"
	(OSPlatform current isMacOS and: [ destination exists not ]) ifTrue: [
		"the clone keeps the source's whole mode (sticky bit included), as fclonefileat does for Rust: no chmod"
		([ StlPosix clonefile: source fullName to: destination fullName ] on: Error do: [ :e | -1 ]) = 0 ifTrue: [ ^ true ] ].
	flags := OSPlatform current isMacOS ifTrue: [ '-c' ] ifFalse: [ '--reflink=auto' ].
	result := StlProcess runInBackground: { '/bin/cp'. flags. source fullName. destination fullName }.
	result first = 0 ifFalse: [
		"no clone support (another file system): a plain copy"
		result := StlProcess runInBackground: { '/bin/cp'. source fullName. destination fullName } ].
	result first = 0 ifFalse: [
		^ StlError code: 'copy_failed' message: (self copyErrorTo: destination output: result second) exit: 1 ].
	StlPosix chmod: destination fullName mode: (self modeOf: source).
	^ true
]

{ #category : 'copying' }
StlFiles class >> copyErrorTo: destination output: cpOutput [
	"Why fs::copy would have failed once the source opened: the destination's open error, else the error cp printed
	(its last ': ' part is a strerror text)."
	| line text |
	(self writeErrorText: destination) ifNotNil: [ :text | ^ text ].
	line := ((StlJson rustLines: cpOutput) reject: [ :l | l stlTrim isEmpty ]) ifEmpty: [ '' ] ifNotEmpty: [ :ls | ls last ].
	text := (line includesSubstring: ': ') ifTrue: [ (line copyAfterLast: $:) stlTrim ] ifFalse: [ '' ].
	^ (StlPosix errnoForText: text)
		ifNil: [ line stlTrim ifEmpty: [ 'cannot copy to ' , destination fullName ] ]
		ifNotNil: [ :errno | StlPosix ioErrorText: errno ]
]

{ #category : 'copying' }
StlFiles class >> modeOf: aFileReference [
	"The permission bits (st_mode & 07777)."
	^ aFileReference permissions posixPermission
]

{ #category : 'copying' }
StlFiles class >> symlink: target to: link [
	"std::os::unix::fs::symlink (errors ignored, as in Rust's link_or_copy). ln runs with the caller's umask: the
	link's own mode (shown by ls -l) is the one the user's tools would give it."
	self symlinkTo: target fullName at: link fullName
]

{ #category : 'copying' }
StlFiles class >> symlinkTo: aTargetString at: aLinkPath [
	"std::os::unix::fs::symlink with the target string exactly as given (a relative target stays relative); errors
	are ignored. The link gets the mode the caller's umask gives it (macOS keeps a mode on links): symlink(2), then
	lchmod; ln in a shell only when the FFI call is not there."
	([ StlPosix symlink: aTargetString at: aLinkPath ] on: Error do: [ :e | nil ]) ifNotNil: [ :r |
		(r = 0 and: [ OSPlatform current isMacOS ]) ifTrue: [
			[ StlPosix lchmod: aLinkPath mode: (8r777 bitAnd: self umask bitInvert) ] on: Error do: [ :e | nil ] ].
		^ self ].
	StlProcess runQuick: { '/bin/sh'. '-c'. 'umask ' , (self umask printStringBase: 8) , '; exec /bin/ln -s "$1" "$2"'. 'sh'. aTargetString. aLinkPath }
]

{ #category : 'deleting' }
StlFiles class >> deleteTree: aFileReference [
	"fs::remove_dir_all (errors ignored): symbolic links are removed, never followed."
	[ self removeTree: aFileReference ] on: Error do: [ :e | nil ]
]

{ #category : 'deleting' }
StlFiles class >> removeTree: aFileReference [
	(aFileReference isSymlink not and: [ aFileReference isDirectory ]) ifTrue: [
		aFileReference children do: [ :c | [ self removeTree: c ] on: Error do: [ :e | nil ] ] ].
	(aFileReference isSymlink or: [ aFileReference exists ]) ifTrue: [ aFileReference delete ]
]

{ #category : 'errors' }
StlFiles class >> readErrorText: aFileReference [
	"Why fs::read / read_to_string fails before reading (the open: Permission denied, Not a directory, ...; a
	directory opens and fails on read: Is a directory), or nil when it can be read."
	(StlPosix accessErrno: aFileReference fullName mode: 4) ifNotNil: [ :errno | ^ StlPosix ioErrorText: errno ].
	^ aFileReference isDirectory ifTrue: [ StlPosix ioErrorText: 21 ] ifFalse: [ nil ]
]

{ #category : 'errors' }
StlFiles class >> writeErrorText: aFileReference [
	"Why fs::write / File::create would fail on this path (its open error), or nil when it opens. A new file is
	created to find out (as the failed write would have); an existing one is only checked with access(2), which
	never blocks."
	| errno |
	errno := aFileReference isDirectory
		ifTrue: [ 21 ]
		ifFalse: [
			(StlPosix accessErrno: aFileReference fullName mode: 0) isNil
				ifTrue: [ StlPosix accessErrno: aFileReference fullName mode: 2 ]
				ifFalse: [ StlPosix openErrno: aFileReference fullName mode: 'a' ] ].
	^ errno ifNotNil: [ StlPosix ioErrorText: errno ]
]
