"
Starting and stopping work images, shared by the commands start, stop, instances, image clone and (later) test run
--fresh. Rust: main::start_quiet, main::stop_quiet, main::stop_losses and the temporary-instance helpers of testrun.rs
(owner_pid, orphaned, is_orphaned, remove_files).

Everything is on the class side. The reusable entry points:
	StlLifecycle startQuiet: aTarget cli: aCli opts: aDictionary
		the result dictionary of start_quiet, or an StlError with Rust's code, message and exit code.
		aDictionary (may be empty) holds the StartOpts: 'vm' 'image' (path strings), 'gui' 'gtk' (booleans),
		'vm_args' (an Array of strings), 'pharo' (an Integer).
	StlLifecycle stopQuiet: aTarget cli: aCli
		quit the image (kept on disk), wait for the process, kill it after 10 s; no output.
	StlLifecycle ownerPid: aName / orphanedTemporary:kept:instanceAlive:ownerAlive: / isOrphaned: / removeFiles:

Paths keep Rust's display: a state directory given as a relative path stays relative in what is printed and written
(StlTarget pathString:), while every file access resolves it against the launcher's working directory.
"
Class {
	#name : 'StlLifecycle',
	#superclass : 'Object',
	#package : 'StLiveControl'
}

{ #category : 'constants' }
StlLifecycle class >> portWaitSeconds [
	"main::start_quiet: how long start waits for the port file."
	^ 60
]

{ #category : 'constants' }
StlLifecycle class >> gitignoreText [
	^ '# created by stlive: local state, never commit' , String lf , '*' , String lf
]

{ #category : 'starting' }
StlLifecycle class >> startQuiet: aTarget cli: aCli opts: aDictionary [
	"main::start_quiet: start an instance and wait for its port file. Answers the result dictionary."
	| opt pharo saved savedVm savedImage savedVersion explicitFiles useSaved wanted vm image version files serve srcDir logPath pid |
	opt := [ :k | aDictionary at: k ifAbsent: [ nil ] ].
	pharo := opt value: 'pharo'.
	(self alreadyRunning: aTarget cli: aCli) ifNotNil: [ :r | ^ r ].
	saved := aTarget config.
	savedVm := (saved at: 'vm' ifAbsent: [ nil ]) ifNotNil: [ :v | v isString ifTrue: [ v ] ifFalse: [ nil ] ].
	savedImage := (saved at: 'image' ifAbsent: [ nil ]) ifNotNil: [ :v | v isString ifTrue: [ v ] ifFalse: [ nil ] ].
	savedVersion := self savedVersion: saved vm: savedVm image: savedImage cli: aCli.
	explicitFiles := (opt value: 'vm') notNil or: [ (opt value: 'image') notNil ].
	useSaved := true.
	(pharo notNil and: [ savedVersion notNil and: [ pharo ~= savedVersion and: [ explicitFiles not ] ] ]) ifTrue: [
		(savedImage notNil and: [ (self file: savedImage cli: aCli) exists ]) ifTrue: [
			^ StlError
				code: 'pharo_mismatch'
				message: 'Instance ''' , aTarget name , ''' runs Pharo ' , savedVersion printString , ' (image ' , savedImage , '); --pharo '
					, pharo printString , ' cannot change that. Use another instance name (-i), or stop it and delete its image to start it fresh from the Pharo '
					, pharo printString , ' template.'
				exit: 2 ].
		useSaved := false ].
	wanted := pharo ifNil: [ useSaved ifTrue: [ savedVersion ] ifFalse: [ nil ] ].
	vm := (opt value: 'vm') ifNil: [ useSaved ifTrue: [ savedVm ] ifFalse: [ nil ] ].
	image := (opt value: 'image') ifNil: [ useSaved ifTrue: [ savedImage ] ifFalse: [ nil ] ].
	files := self vm: vm image: image wanted: wanted target: aTarget cli: aCli.
	vm := files first.
	image := files second.
	version := files third.
	self rebuildDeletedImage: image version: version target: aTarget cli: aCli.
	vm := self absolute: vm cli: aCli.
	image := self absolute: image cli: aCli.
	self quietly: [ StlFiles ensureDirectory: aTarget dir ].
	(aTarget dir / '.gitignore') exists ifFalse: [ self quietly: [ StlFiles writeText: self gitignoreText to: aTarget dir / '.gitignore' ] ].
	self quietly: [ aTarget writeConfig: (OrderedDictionary new at: 'vm' put: vm; at: 'image' put: image; at: 'pharo' put: version; yourself) ].
	serve := aTarget path: 'serve.st'.
	self quietly: [ StlFiles writeText: StlHome serveSt to: serve ].
	srcDir := [ aCli home writeSources ] on: Error do: [ :e | nil ].
	StlPosix unlink: (aTarget path: 'port.json') fullName.
	logPath := aTarget path: 'log'.
	self createLog: logPath cli: aCli.
	pid := self
		spawnVm: vm
		argv: (self modeArgs: aDictionary) , { image } , (StlHome stServeArgs: version script: (aTarget pathString: 'serve.st'))
		env: (self startEnvironment: aTarget sources: srcDir cli: aCli)
		cli: aCli
		log: logPath.
	self quietly: [ StlFiles writeText: pid printString to: (aTarget path: 'pid') ].
	^ self waitForPort: aTarget pid: pid version: version sources: srcDir cli: aCli
]

{ #category : 'starting' }
StlLifecycle class >> createLog: aFileReference cli: aCli [
	"File::create(&log_path).expect(""cannot create log file""): when the log cannot be created, Rust panics."
	| why |
	[ StlFiles writeBytes: #[] to: aFileReference ] on: Error do: [ :e |
		"The OS's reason, from the shell's own attempt (which creates the file when only Pharo failed). bash, not
		/bin/sh: dash (Debian, Ubuntu) words it in its own way ('Directory nonexistent') instead of strerror."
		why := StlProcess
			outputOf: { '/bin/bash'. '-c'. 'exec 2>&1; umask ' , (StlFiles umask printStringBase: 8) , '; : > "$1"'. 'sh'. aFileReference fullName }
			env: nil
			timeoutMs: 30000.
		(why notNil and: [ why isEmpty ]) ifTrue: [ ^ self ].
		self panic: 'cannot create log file: ' , (self rustIoError: (why ifNil: [ '' ]) stlTrim) at: 'src/main.rs:1068:38' cli: aCli ]
]

{ #category : 'starting' }
StlLifecycle class >> rustIoError: aShellMessage [
	"Debug of an io::Error from the OS: Os { code: N, kind: K, message: ""strerror"" }. aShellMessage ends with the
	strerror text (sh: PATH: Permission denied)."
	| message entry |
	message := (aShellMessage includesSubstring: ': ')
		ifTrue: [ aShellMessage copyFrom: (aShellMessage findLastOccurrenceOfString: ': ' startingAt: 1) + 2 to: aShellMessage size ]
		ifFalse: [ aShellMessage ].
	entry := self osErrors detect: [ :each | each first = message ] ifNone: [ { message. 0. 'Uncategorized'. 0 } ].
	^ 'Os { code: ' , (OSPlatform current isMacOS ifTrue: [ entry second ] ifFalse: [ entry fourth ]) printString , ', kind: '
		, entry third , ', message: ' , (StlJson string: message) , ' }'
]

{ #category : 'starting' }
StlLifecycle class >> osErrors [
	"{ strerror. errno on macOS. io::ErrorKind. errno on Linux } for the errors creating a file can give."
	^ #( #( 'Operation not permitted' 1 'PermissionDenied' 1 )
		#( 'No such file or directory' 2 'NotFound' 2 )
		#( 'Permission denied' 13 'PermissionDenied' 13 )
		#( 'Not a directory' 20 'NotADirectory' 20 )
		#( 'Is a directory' 21 'IsADirectory' 21 )
		#( 'Too many open files' 24 'Uncategorized' 24 )
		#( 'No space left on device' 28 'StorageFull' 28 )
		#( 'Read-only file system' 30 'ReadOnlyFilesystem' 30 )
		#( 'Too many levels of symbolic links' 62 'FilesystemLoop' 40 )
		#( 'File name too long' 63 'InvalidFilename' 36 )
		#( 'Disc quota exceeded' 69 'QuotaExceeded' 122 )
		#( 'Disk quota exceeded' 69 'QuotaExceeded' 122 ) )
]

{ #category : 'starting' }
StlLifecycle class >> panic: aMessage at: aLocation cli: aCli [
	"A Rust panic in the main thread: the message on stderr, exit 101, nothing logged and nothing on stdout. The
	thread id cannot be Rust's (an OS thread id); the launcher's pid stands in for it. The request then ends with a
	plain Error, which StlControl drops because the exit code has been sent (no cleanup runs, as in Rust)."
	| note |
	note := ((aCli envAt: 'RUST_BACKTRACE') ifNil: [ '0' ]) = '0'
		ifTrue: [ String lf , 'note: run with `RUST_BACKTRACE=1` environment variable to display a backtrace' ]
		ifFalse: [ '' ].
	aCli connection err: String lf , 'thread ''main'' (' , ((aCli envAt: 'STL_CLIENT_PID') ifNil: [ '0' ]) , ') panicked at '
		, aLocation , ':' , String lf , aMessage , note.
	aCli connection exit: 101.
	^ Error signal: 'panicked: ' , aMessage
]

{ #category : 'starting' }
StlLifecycle class >> alreadyRunning: aTarget cli: aCli [
	"The answer for an instance that already runs and answers ping, else nil. A transport failure of the ping is
	signalled, as Rust's `?` does."
	| r |
	(aTarget alive and: [ aTarget portInfo notNil ]) ifFalse: [ ^ nil ].
	r := aCli callTarget: aTarget command: 'ping' args: OrderedDictionary new timeoutMs: 3000.
	(r isDictionary and: [ (r at: 'ok' ifAbsent: [ nil ]) == true ]) ifFalse: [ ^ nil ].
	^ OrderedDictionary new
		at: 'already_running' put: true;
		at: 'port' put: (self port: aTarget portInfo);
		yourself
]

{ #category : 'starting' }
StlLifecycle class >> savedVersion: saved vm: savedVm image: savedImage cli: aCli [
	"The Pharo version an instance remembers; an older config without one is detected from its image now."
	| v |
	v := saved at: 'pharo' ifAbsent: [ nil ].
	(v isInteger and: [ v >= 0 ]) ifTrue: [ ^ v ].
	(savedVm notNil and: [ savedImage notNil and: [ (self file: savedImage cli: aCli) exists ] ]) ifFalse: [ ^ nil ].
	^ StlHome detectVersionVm: savedVm image: savedImage env: (self callerEnvironment: aCli) cwd: aCli cwd
]

{ #category : 'starting' }
StlLifecycle class >> vm: vmOrNil image: imageOrNil wanted: wanted target: aTarget cli: aCli [
	"{vm. image. version}: both files given (version from --pharo, the config or detected), else the template of
	the wanted version, its image copied for the instance unless an image was given."
	| version template img |
	(vmOrNil notNil and: [ imageOrNil notNil ]) ifTrue: [
		version := wanted ifNil: [ StlHome detectVersionVm: vmOrNil image: imageOrNil env: (self callerEnvironment: aCli) cwd: aCli cwd ].
		version ifNil: [
			^ StlError code: 'pharo_unknown' message: 'Cannot tell which Pharo version ' , imageOrNil , ' is; pass --pharo 13 or --pharo 14.' exit: 2 ].
		^ { vmOrNil. imageOrNil. version } ].
	template := aCli home template: wanted.
	template ifNil: [ ^ StlError code: 'not_initialized' message: (self notInitializedMessage: wanted) exit: 2 ].
	img := imageOrNil ifNil: [ self instanceImage: template image target: aTarget cli: aCli ].
	^ { vmOrNil ifNil: [ template vm ]. img. template version }
]

{ #category : 'starting' }
StlLifecycle class >> instanceImage: aTemplateImage target: aTarget cli: aCli [
	"init::instance_image; a failure is image_copy_failed (exit 3) with the io::Error text of the copy."
	| dest |
	dest := aTarget path: 'image'.
	dest exists ifTrue: [ ^ aTarget pathString: 'image' ].
	[ self instanceImage: aTemplateImage dir: aTarget dir name: aTarget name cli: aCli ]
		on: StlError
		do: [ :e | ^ StlError code: 'image_copy_failed' message: e messageText exit: 3 ].
	^ aTarget pathString: 'image'
]

{ #category : 'starting' }
StlLifecycle class >> instanceImage: aTemplateImage dir: aDirectory name: aName cli: aCli [
	"init::instance_image with the template image as the config gives it (a relative path is resolved against the
	launcher's directory): the instance's copy of the image and the changes file, and a link to each file with the
	extension 'sources' (not a file named '.sources'). A link points to Path::parent of the template as given joined
	with the name (Rust links e.path()): relative when the template path is relative. Answers the image path string."
	| dest tmpl shownDir dir |
	dest := aDirectory asFileReference / (aName , '.image').
	dest exists ifTrue: [ ^ dest fullName ].
	tmpl := self file: aTemplateImage cli: aCli.
	StlFiles ensureDirectory: dest parent.
	StlFiles copy: tmpl to: dest.
	(tmpl withExtension: 'changes') isFile ifTrue: [
		[ StlFiles copy: (tmpl withExtension: 'changes') to: (dest withExtension: 'changes') ] on: StlError do: [ :e | nil ] ].
	shownDir := self parentOf: aTemplateImage.
	"read_dir of an empty parent fails: a bare file name links nothing"
	shownDir isEmpty ifTrue: [ ^ dest fullName ].
	dir := self file: shownDir cli: aCli.
	dir isDirectory ifFalse: [ ^ dest fullName ].
	dir children do: [ :e |
		(self extensionOf: e basename) = 'sources' ifTrue: [
			| link |
			link := dest parent / e basename.
			link exists ifFalse: [ self symlink: (self join: shownDir name: e basename) to: link ] ] ].
	^ dest fullName
]

{ #category : 'starting' }
StlLifecycle class >> symlink: aTargetString to: aLink [
	"std::os::unix::fs::symlink with the target exactly as given (errors ignored, as in link_or_copy)."
	StlFiles symlinkTo: aTargetString at: aLink fullName
]

{ #category : 'starting' }
StlLifecycle class >> rebuildDeletedImage: image version: version target: aTarget cli: aCli [
	"A deleted instance image (one in the state directory) is copied from the template again."
	((self file: image cli: aCli) exists not and: [ self path: (self parentOf: image) equals: aTarget stateDir ]) ifFalse: [ ^ self ].
	(aCli home template: version) ifNotNil: [ :t |
		[ self instanceImage: t image dir: aTarget dir name: aTarget name cli: aCli ] on: Error do: [ :e | nil ] ]
]

{ #category : 'starting' }
StlLifecycle class >> notInitializedMessage: aVersionOrNil [
	^ aVersionOrNil
		ifNil: [ 'No Pharo set up yet. Run `stlive init` once (downloads Pharo and builds the image; `--pharo 13` or `--pharo 14` picks the version), or pass --vm and --image.' ]
		ifNotNil: [ :n |
			| v |
			v := n printString.
			'No Pharo ' , v , ' template yet. Run `stlive init --pharo ' , v , '` once (downloads Pharo ' , v , ' and builds the image), or pass --vm and --image.' ]
]

{ #category : 'starting' }
StlLifecycle class >> modeArgs: aDictionary [
	"headless | --gui: the window | --gtk: worker process; then the --vm-arg options (VM options precede the image)."
	| mode |
	mode := (aDictionary at: 'gui' ifAbsent: [ false ]) == true
		ifTrue: [ #() ]
		ifFalse: [
			(aDictionary at: 'gtk' ifAbsent: [ false ]) == true
				ifTrue: [ #( '--worker' '--headless' ) ]
				ifFalse: [ #( '--headless' ) ] ].
	^ mode , (aDictionary at: 'vm_args' ifAbsent: [ #() ]) asArray
]

{ #category : 'starting' }
StlLifecycle class >> startEnvironment: aTarget sources: srcDirOrNil cli: aCli [
	"The caller's environment (as Rust's Command inherits it) plus the server's variables."
	| env |
	env := self callerEnvironment: aCli.
	env at: 'STLIVE_PORTFILE' put: (aTarget pathString: 'port.json').
	env at: 'STLIVE_SOURCES_HASH' put: StlHome sourcesHash.
	srcDirOrNil ifNotNil: [ :d | env at: 'STLIVE_SRC' put: d ].
	^ env
]

{ #category : 'processes' }
StlLifecycle class >> callerEnvironment: aCli [
	"The launcher's environment without the two variables the launcher adds for the control image."
	^ StlProcess childEnvironment: aCli env
]

{ #category : 'processes' }
StlLifecycle class >> spawnVm: vm argv: argv env: env cli: aCli log: logFile [
	"Start the VM detached in the caller's working directory with the caller's umask; answer its pid. A VM that
	cannot be executed is spawn_failed, with the error Rust's Command reports."
	(self spawnError: vm env: env cli: aCli) ifNotNil: [ :err |
		^ StlError code: 'spawn_failed' message: 'Cannot start ' , vm , ': ' , err exit: 3 ].
	"The caller's umask: StlProcess sets it (launchScript)."
	^ StlProcess
		spawn: { vm } , argv
		env: env
		cwd: aCli cwd
		output: logFile fullName
]

{ #category : 'processes' }
StlLifecycle class >> spawnError: aProgram env: env cli: aCli [
	"The io::Error text of a failing spawn of aProgram, or nil when it can be executed (Command's PATH search)."
	^ StlCommandLine spawnErrorFor: aProgram env: env cwd: aCli cwd
]

{ #category : 'starting' }
StlLifecycle class >> waitForPort: aTarget pid: pid version: version sources: srcDir cli: aCli [
	"Poll for the port file (every 100 ms, at most 60 s); stop early when the image ended."
	| deadline ended |
	deadline := Time millisecondClockValue + (self portWaitSeconds * 1000).
	[ Time millisecondClockValue < deadline ] whileTrue: [
		aTarget portInfo ifNotNil: [ :info |
			aCli home rememberStateDir: aTarget dir fullName.
			^ self startedResult: info pid: pid version: version sources: srcDir target: aTarget ].
		(StlPosix pidAlive: pid) ifFalse: [ deadline := 0 ] ifTrue: [ (Delay forMilliseconds: 100) wait ] ].
	ended := (StlPosix pidAlive: pid) not.
	^ self startFailed: aTarget pid: pid ended: ended
]

{ #category : 'starting' }
StlLifecycle class >> startedResult: info pid: pid version: version sources: srcDir target: aTarget [
	| at |
	at := [ :k | info isDictionary ifTrue: [ info at: k ifAbsent: [ nil ] ] ifFalse: [ nil ] ].
	^ OrderedDictionary new
		at: 'started' put: true;
		at: 'pid' put: pid;
		at: 'port' put: (at value: 'port');
		at: 'epoch' put: (at value: 'epoch');
		at: 'pharo' put: (at value: 'pharo');
		at: 'pharo_major' put: version;
		at: 'log' put: (aTarget pathString: 'log');
		at: 'sources' put: srcDir;
		yourself
]

{ #category : 'starting' }
StlLifecycle class >> startFailed: aTarget pid: pid ended: ended [
	"start_failed (exit 3) with the last 15 lines of the log, after a note in the log itself."
	| p note message logFile |
	p := pid printString.
	ended
		ifTrue: [
			note := 'stlive: port file not written: the image ended (pid ' , p , ')'.
			message := 'The image ended before it published its port (pid ' , p , ')' ]
		ifFalse: [
			note := 'stlive: port file not written within ' , self portWaitSeconds printString , ' s (pid ' , p , ')'.
			message := 'The image did not publish its port within ' , self portWaitSeconds printString , ' s (pid ' , p
				, '; still running: `stlive stop --force` ends it)' ].
	logFile := aTarget path: 'log'.
	self quietly: [ StlFiles appendLine: note to: logFile ].
	^ StlError
		code: 'start_failed'
		message: message , '. Log: ' , (aTarget pathString: 'log') , String lf , 'Last lines of the log:' , String lf
			, (self lastLines: 15 of: logFile)
		exit: 3
]

{ #category : 'starting' }
StlLifecycle class >> lastLines: n of: aFileReference [
	"main::last_lines: empty when the file cannot be read as UTF-8."
	| lines |
	lines := StlJson rustLines: ((StlFiles readText: aFileReference) ifNil: [ '' ]).
	^ String lf join: (lines allButFirst: (lines size - n max: 0))
]

{ #category : 'stopping' }
StlLifecycle class >> stopQuiet: aTarget cli: aCli [
	"main::stop_quiet: ask the image to quit (it may not answer), wait up to 10 s, then kill it; remove the port and
	pid files. The image stays on disk."
	| deadline |
	[ aCli
		callTarget: aTarget
		command: 'image.stop'
		args: (OrderedDictionary new at: 'force' put: true; yourself)
		timeoutMs: 5000 ] on: Error do: [ :e | nil ].
	deadline := Time millisecondClockValue + 10000.
	[ aTarget alive and: [ Time millisecondClockValue < deadline ] ] whileTrue: [ (Delay forMilliseconds: 100) wait ].
	aTarget alive ifTrue: [ aTarget pid ifNotNil: [ :p | StlPosix killHard: p ] ].
	"remove_file (unlink: a directory of that name stays)"
	StlPosix unlink: (aTarget path: 'port.json') fullName.
	StlPosix unlink: (aTarget path: 'pid') fullName
]

{ #category : 'stopping' }
StlLifecycle class >> lossesIn: aStatusResponse [
	"main::stop_losses: (label -> count) for every count above zero, or nil when the image does not report all three."
	| r counts |
	r := aStatusResponse at: 'result' ifAbsent: [ nil ].
	r isDictionary ifFalse: [ ^ nil ].
	counts := {
		'suspended debug session(s)' -> (r at: 'suspended_sessions' ifAbsent: [ nil ]).
		'unsaved change(s) (write them with `stlive save`)' -> (r at: 'unsaved_changes' ifAbsent: [ nil ]).
		'object reference(s) (`stlive obj release --all` gives them up)' -> (r at: 'object_refs' ifAbsent: [ nil ]) }.
	(counts allSatisfy: [ :a | a value isInteger and: [ a value >= 0 ] ]) ifFalse: [ ^ nil ].
	^ counts select: [ :a | a value > 0 ]
]

{ #category : 'temporary instances' }
StlLifecycle class >> ownerPid: aName [
	"testrun::owner_pid: the pid in a temporary instance's name fresh-<pid>-<ms>, or nil."
	(aName beginsWith: 'fresh-') ifFalse: [ ^ nil ].
	^ self parseI32: ((aName allButFirst: 6) copyUpTo: $-)
]

{ #category : 'temporary instances' }
StlLifecycle class >> orphanedTemporary: temporary kept: kept instanceAlive: instanceAlive ownerAlive: ownerAlive [
	"testrun::orphaned: a temporary instance nobody can use any more (image dead, or owner gone and not kept)."
	^ temporary and: [ instanceAlive not or: [ kept not and: [ ownerAlive not ] ] ]
]

{ #category : 'temporary instances' }
StlLifecycle class >> isTemporary: aTarget [
	^ aTarget isTemporary
]

{ #category : 'temporary instances' }
StlLifecycle class >> isOrphaned: aTarget [
	"testrun::is_orphaned"
	| cfg ownerAlive |
	cfg := aTarget config.
	ownerAlive := (self ownerPid: aTarget name) ifNil: [ false ] ifNotNil: [ :p | StlPosix pidAlive: p ].
	^ self
		orphanedTemporary: (cfg at: 'temporary' ifAbsent: [ nil ]) == true
		kept: (cfg at: 'kept' ifAbsent: [ nil ]) == true
		instanceAlive: aTarget alive
		ownerAlive: ownerAlive
]

{ #category : 'temporary instances' }
StlLifecycle class >> removeFiles: aTarget [
	"testrun::remove_files"
	aTarget removeFiles
]

{ #category : 'helpers' }
StlLifecycle class >> port: aPortInfo [
	"info[""port""]: nil unless the port file is an object with a port."
	^ aPortInfo isDictionary ifTrue: [ aPortInfo at: 'port' ifAbsent: [ nil ] ] ifFalse: [ nil ]
]

{ #category : 'helpers' }
StlLifecycle class >> parseI32: aString [
	"str::parse::<i32>: an optional sign, then digits, within the i32 range; nil otherwise."
	| digits sign n |
	sign := 1.
	digits := aString.
	(digits notEmpty and: [ digits first = $+ or: [ digits first = $- ] ]) ifTrue: [
		digits first = $- ifTrue: [ sign := -1 ].
		digits := digits allButFirst ].
	(digits notEmpty and: [ digits allSatisfy: [ :c | c between: $0 and: $9 ] ]) ifFalse: [ ^ nil ].
	n := sign * digits asInteger.
	^ (n between: -2147483648 and: 2147483647) ifTrue: [ n ] ifFalse: [ nil ]
]

{ #category : 'helpers' }
StlLifecycle class >> quietly: aBlock [
	"Rust's `let _ = ...`: a failing write is ignored."
	^ aBlock on: Error do: [ :e | nil ]
]

{ #category : 'paths' }
StlLifecycle class >> file: aPathString cli: aCli [
	"A path of the command line or a config file, as a FileReference resolved against the launcher's directory."
	^ (aCli absolute: aPathString) asFileReference
]

{ #category : 'paths' }
StlLifecycle class >> absolute: aPathString cli: aCli [
	"platform::absolute: canonical when the file exists, else as given."
	^ (StlPosix realpath: (aCli absolute: aPathString)) ifNil: [ aPathString ]
]

{ #category : 'paths' }
StlLifecycle class >> parentOf: aPathString [
	"Path::parent as a string ('' for a bare file name, '/' for a file in the root)."
	| p i |
	p := self withoutTrailingSlashes: aPathString.
	i := p lastIndexOf: $/.
	i = 0 ifTrue: [ ^ '' ].
	i = 1 ifTrue: [ ^ '/' ].
	^ self withoutTrailingSlashes: (p first: i - 1)
]

{ #category : 'paths' }
StlLifecycle class >> withoutTrailingSlashes: aPathString [
	| p |
	p := aPathString.
	[ p size > 1 and: [ p last = $/ ] ] whileTrue: [ p := p allButLast ].
	^ p
]

{ #category : 'paths' }
StlLifecycle class >> path: aPathString equals: otherPathString [
	"Path equality by components, as Rust's Path ==: repeated slashes and '.' components do not count, except a
	leading '.' of a relative path (Component::CurDir): './sd' is not 'sd'."
	| parts |
	parts := [ :s |
		| cs |
		cs := ((s splitOn: $/) reject: [ :c | c isEmpty or: [ c = '.' ] ]) asArray.
		(s = '.' or: [ s beginsWith: './' ])
			ifTrue: [ { '.' } , cs ]
			ifFalse: [ cs ] ].
	((aPathString beginsWith: '/') = (otherPathString beginsWith: '/')) ifFalse: [ ^ false ].
	^ (parts value: aPathString) = (parts value: otherPathString)
]

{ #category : 'paths' }
StlLifecycle class >> join: aDirString name: aName [
	"Path::join for a relative name, as displayed."
	aDirString isEmpty ifTrue: [ ^ aName ].
	^ (aDirString last = $/) ifTrue: [ aDirString , aName ] ifFalse: [ aDirString , '/' , aName ]
]

{ #category : 'paths' }
StlLifecycle class >> extensionOf: aPathString [
	"Path::extension of the last component, or nil."
	| name i |
	name := self fileNameOf: aPathString.
	(name isNil or: [ name = '..' ]) ifTrue: [ ^ nil ].
	i := name lastIndexOf: $. .
	i <= 1 ifTrue: [ ^ nil ].
	^ name allButFirst: i
]

{ #category : 'paths' }
StlLifecycle class >> fileNameOf: aPathString [
	"Path::file_name (nil for a path ending in '..' or the root)."
	| p name |
	p := self withoutTrailingSlashes: aPathString.
	name := p copyAfterLast: $/.
	(p includes: $/) ifFalse: [ name := p ].
	(name isEmpty or: [ name = '..' or: [ name = '/' ] ]) ifTrue: [ ^ nil ].
	^ name
]

{ #category : 'paths' }
StlLifecycle class >> path: aPathString withExtension: anExtension [
	"Path::with_extension: the extension of the file name replaced (or added)."
	| p name stem dir |
	name := self fileNameOf: aPathString.
	name ifNil: [ ^ aPathString ].
	p := self withoutTrailingSlashes: aPathString.
	dir := p allButLast: name size.
	stem := (self extensionOf: p) ifNil: [ name ] ifNotNil: [ :ext | name allButLast: ext size + 1 ].
	^ dir , stem , '.' , anExtension
]

{ #category : 'arguments' }
StlLifecycle class >> pathOption: aName args: anArgs [
	"A PathBuf option as clap reads it: an empty value or a separate word that looks like an option is a usage error.
	(clap would accept '--vm=-x'; it is refused here as well, see accepted differences.)"
	^ (anArgs option: aName) ifNotNil: [ :v | self checkedPath: v for: aName ]
]

{ #category : 'arguments' }
StlLifecycle class >> checkedPath: aString for: aName [
	aString isEmpty ifTrue: [ StlError usage: 'a value is required for ''' , aName , ''' but none was supplied' ].
	^ self checkedValue: aString for: aName
]

{ #category : 'arguments' }
StlLifecycle class >> checkedValue: aString for: aName [
	((aString beginsWith: '-') and: [ aString size > 1 ]) ifTrue: [ StlError usage: 'unexpected argument ''' , aString , ''' found' ].
	^ aString
]

{ #category : 'arguments' }
StlLifecycle class >> integerOption: aName args: anArgs max: aMax [
	"An unsigned option (u16, u32) within 0..aMax, or nil."
	^ (anArgs integer: aName) ifNotNil: [ :n |
		n > aMax ifTrue: [ StlError usage: 'invalid value ''' , n printString , ''' for ''' , aName , ''': ' , n printString , ' is not in 0..=' , aMax printString ].
		n ]
]

{ #category : 'arguments' }
StlLifecycle class >> envPath: aName cli: aCli [
	"clap `env = NAME` for a PathBuf option: unset is absent, an empty value is a usage error."
	| v |
	v := (aCli rawEnvAt: aName) ifNil: [ ^ nil ].
	v isEmpty ifTrue: [ StlError usage: 'a value is required (from ' , aName , ') but none was supplied' ].
	^ v
]

{ #category : 'responses' }
StlLifecycle class >> ok: aResult [
	^ OrderedDictionary new
		at: 'ok' put: true;
		at: 'result' put: aResult;
		yourself
]
