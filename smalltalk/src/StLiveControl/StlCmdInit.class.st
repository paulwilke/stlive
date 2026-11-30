"
stlive init [--pharo N] [--force] [--vm VM --image IMAGE]: one-time setup of a Pharo template (init::init,
platform::download_pharo, find_vm).

Steps as in Rust: the version (--pharo, the local image's, the default template's, else 14) and whether it is the
default template (pharo/, config.json) or an additional one (pharoN/, config-N.json); the base image (copied from
--image, or downloaded from get.pharo.org with curl and bash); the source tree and prepare.st; the NeoJSON image
(cached, with its marker neojson.ok); stlive.image with the StLive package (prepare.st), whose log is scanned for
problems; last the config. Progress lines go to stderr as they happen; children run through StlProcess, so the
control image keeps serving other launchers during a long init.

Paths are shown as Rust shows them (built from STLIVE_HOME as given); files are reached through the launcher's
working directory.
"
Class {
	#name : 'StlCmdInit',
	#superclass : 'StlCommand',
	#instVars : [
		'home',
		'force',
		'localVm',
		'localImage',
		'pharo',
		'version',
		'isDefault',
		'pharoDir',
		'vm'
	],
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdInit class >> paths [
	^ #( 'init' )
]

{ #category : 'constants' }
StlCmdInit class >> problemMarkers [
	"What init::init looks for in prepare.log."
	^ #( 'Syntax Error' 'Missing opener' 'did not understand' 'Error:' 'Undeclared' )
]

{ #category : 'constants' }
StlCmdInit class >> noTimeoutMs [
	"Rust waits for the VM without a limit."
	^ 7 * 24 * 3600 * 1000
]

{ #category : 'running' }
StlCmdInit >> run [
	| result |
	Processor activeProcess priority: Processor userBackgroundPriority.
	pharo := StlLifecycle integerOption: '--pharo' args: args max: 4294967295.
	force := args flag: '--force'.
	localVm := args path: '--vm'.
	localImage := args path: '--image'.
	args done.
	(localVm notNil and: [ localImage isNil ]) ifTrue: [
		StlError usage: 'the following required arguments were not provided: --image <IMAGE>' ].
	(localImage notNil and: [ localVm isNil ]) ifTrue: [
		StlError usage: 'the following required arguments were not provided: --vm <VM>' ].
	home := cli home dirString.
	result := [ cli connection cancellableDo: [ self initialise ] ]
		on: Error
		do: [ :e |
			((e isKindOf: StlError) and: [ e code = 'init_failed' ]) ifTrue: [ e pass ].
			self fail: e messageText asString ].
	cli emit: (OrderedDictionary new at: 'ok' put: true; at: 'result' put: result; yourself)
]

{ #category : 'running' }
StlCmdInit >> fail: aMessage [
	^ StlError code: 'init_failed' message: aMessage exit: 1
]

{ #category : 'running' }
StlCmdInit >> initialise [
	| neoWarning image |
	self chooseVersion.
	self ensureDirectory: pharoDir.
	self provideBaseImage.
	self findVm.
	self writeSources.
	neoWarning := self buildNeoJsonImage.
	image := self buildStLiveImage.
	neoWarning ifNotNil: [ :w |
		self progress: 'stlive: warning – ' , w , ' (JSON for applications will not be available; run `stlive init` again with network access)' ].
	^ self remember: image
]

{ #category : 'paths' }
StlCmdInit >> join: aPath with: aName [
	^ StlCommandLine join: aPath with: aName
]

{ #category : 'paths' }
StlCmdInit >> file: aPath [
	"A path as Rust shows it, as a FileReference reached from the launcher's working directory."
	^ (cli absolute: aPath) asFileReference
]

{ #category : 'paths' }
StlCmdInit >> aux: aName [
	"Scratch files of the build: in the home for the default template, in the version's directory otherwise."
	^ isDefault ifTrue: [ self join: home with: aName ] ifFalse: [ self join: pharoDir with: aName ]
]

{ #category : 'paths' }
StlCmdInit >> ensureDirectory: aPath [
	[ StlFiles ensureDirectory: (self file: aPath) ] on: Error do: [ :e | self fail: e messageText ]
]

{ #category : 'paths' }
StlCmdInit >> write: aString to: aFileReference [
	"std::fs::write(..).map_err(|e| e.to_string())?: init_failed with the io::Error text."
	[ StlFiles writeText: aString to: aFileReference ]
		on: Error
		do: [ :e | self fail: ((StlFiles writeErrorText: aFileReference) ifNil: [ e messageText ]) ]
]

{ #category : 'output' }
StlCmdInit >> progress: aLine [
	"eprintln!"
	cli connection err: aLine
]

{ #category : 'version' }
StlCmdInit >> chooseVersion [
	| existingDefault localVersion |
	existingDefault := cli home defaultTemplate.
	localVm ifNotNil: [
		localVersion := self detectVersionVm: localVm image: localImage.
		localVersion ifNil: [
			self fail: 'cannot tell which Pharo version ' , localImage , ' is (no PharoNN.x-….sources file next to it, and `printVersion` gave nothing)' ] ].
	(pharo notNil and: [ localVersion notNil and: [ pharo ~= localVersion ] ]) ifTrue: [
		self fail: '--pharo ' , pharo printString , ' given, but ' , localImage , ' is a Pharo ' , localVersion printString , ' image' ].
	version := pharo ifNil: [ localVersion ifNil: [ existingDefault ifNil: [ StlHome defaultPharo ] ifNotNil: [ :t | t version ] ] ].
	(StlHome supportedPharo includes: version) ifFalse: [
		self fail: 'Pharo ' , version printString , ' is not supported (stlive supports '
			, (' and ' join: (StlHome supportedPharo collect: [ :v | v printString ])) , ')' ].
	isDefault := existingDefault isNil or: [ existingDefault version = version ].
	pharoDir := self join: home with: (isDefault ifTrue: [ 'pharo' ] ifFalse: [ 'pharo' , version printString ])
]

{ #category : 'version' }
StlCmdInit >> detectVersionVm: aVm image: anImage [
	"init::detect_version with the paths as given (relative ones from the launcher's working directory)."
	^ StlHome detectVersionVm: aVm image: anImage env: self childEnv cwd: cli cwd
]

{ #category : 'version' }
StlCmdInit class >> versionInOutput: aString [
	"The first line that starts with 'NN.' or holds 'PharoNN.'."
	^ StlHome versionInOutput: aString
]

{ #category : 'children' }
StlCmdInit >> childEnv [
	"The environment Rust's Command passes on: the launcher's, without the launcher's own STL_UMASK/STL_CLIENT_PID."
	^ StlProcess childEnvironment: cli env
]

{ #category : 'version' }
StlCmdInit >> parentOf: aPath [
	"Path::parent as a string: '' for a bare file name, nil for '/'."
	| p i |
	p := self stripTrailingSlashes: aPath.
	(p isEmpty or: [ p = '/' ]) ifTrue: [ ^ nil ].
	i := p lastIndexOf: $/.
	i = 0 ifTrue: [ ^ '' ].
	i = 1 ifTrue: [ ^ '/' ].
	^ self stripTrailingSlashes: (p first: i - 1)
]

{ #category : 'version' }
StlCmdInit >> stripTrailingSlashes: aPath [
	| p |
	p := aPath.
	[ p size > 1 and: [ p last = $/ ] ] whileTrue: [ p := p allButLast ].
	^ p
]

{ #category : 'version' }
StlCmdInit >> ancestorsOf: aPath [
	"Path::ancestors: the path itself, then each parent."
	| out p |
	out := OrderedCollection new.
	p := aPath.
	[ p notNil ] whileTrue: [
		out add: p.
		p := self parentOf: p ].
	^ out
]

{ #category : 'base image' }
StlCmdInit >> provideBaseImage [
	localImage ifNotNil: [ ^ self copyLocalImage ].
	(force or: [ (self file: (self join: pharoDir with: 'Pharo.image')) exists not or: [ self vmInPharoDir isNil ] ])
		ifTrue: [
			self progress: 'stlive: downloading Pharo ' , version printString , ' (VM + image, ~100 MB) from get.pharo.org ...'.
			self downloadPharo ]
]

{ #category : 'base image' }
StlCmdInit >> copyLocalImage [
	"The image (not onto itself), its changes, and a link to each sources file next to it."
	| target source |
	source := self file: localImage.
	target := self file: (self join: pharoDir with: 'Pharo.image').
	[ self copyUnlessSame: source to: target ] on: StlError do: [ :e | self fail: localImage , ': ' , e messageText ].
	[ self copyUnlessSame: (source withExtension: 'changes') to: (target withExtension: 'changes') ] on: StlError do: [ :e | nil ].
	self linkSourcesFrom: ((self parentOf: localImage) ifNil: [ '' ]) to: target parent
]

{ #category : 'base image' }
StlCmdInit >> linkSourcesFrom: aDirectoryPath to: aDirectory [
	"The sources file must sit next to the image: a link to each *.sources file. The link's target is the path as
	read_dir gives it (the directory as given, joined with the name)."
	| dir |
	aDirectoryPath isEmpty ifTrue: [ ^ self ].
	dir := self file: aDirectoryPath.
	dir isDirectory ifFalse: [ ^ self ].
	dir children do: [ :e |
		((e basename endsWith: '.sources') and: [ e basename ~= '.sources' ]) ifTrue: [
			| link |
			link := aDirectory / e basename.
			link exists ifFalse: [
				"the link gets the caller's umask, as Rust's symlink(2) does"
				StlFiles symlinkTo: (self join: aDirectoryPath with: e basename) at: link fullName ] ] ]
]

{ #category : 'base image' }
StlCmdInit >> copyUnlessSame: source to: destination [
	"init::copy_unless_same: no copy when both are the same file (a copy onto itself would truncate it)."
	| a b |
	a := StlPosix realpath: source fullName.
	b := StlPosix realpath: destination fullName.
	(a notNil and: [ a = b ]) ifTrue: [ ^ self ].
	self copy: source to: destination
]

{ #category : 'base image' }
StlCmdInit >> copy: source to: destination [
	"std::fs::copy with its error text (StlFiles copy:to: gives it)."
	StlFiles copy: source to: destination
]

{ #category : 'base image' }
StlCmdInit >> vmInPharoDir [
	"init::find_vm: the first VM candidate that exists below the Pharo directory (as Rust shows it)."
	^ StlHome vmCandidates
		detect: [ :c | (self file: (self join: pharoDir with: c)) exists ]
		ifFound: [ :c | self join: pharoDir with: c ]
		ifNone: [ nil ]
]

{ #category : 'base image' }
StlCmdInit >> downloadPharo [
	"platform::download_pharo (Unix): the get.pharo.org script with curl, then run with bash in the Pharo directory."
	| script |
	script := self join: pharoDir with: 'get-pharo.sh'.
	self
		run: { 'curl'. '-fsSL'. '-o'. script. 'https://get.pharo.org/64/' , version printString , '0+vm' }
		cwd: cli cwd
		what: 'download of the get.pharo.org script (is curl installed?)'.
	self run: { 'bash'. script } cwd: (cli absolute: pharoDir) what: 'Pharo download (needs curl and unzip)'
]

{ #category : 'children' }
StlCmdInit >> run: argv cwd: aDirectory what: aDescription [
	"platform::run / init::run: Err('<what>: <spawn error>') or Err('<what> failed (<status>)'). Output is inherited
	in Rust (the terminal): here it is passed to the launcher's stderr and stdout after the child ended."
	^ self run: argv env: self childEnv cwd: aDirectory stdout: nil what: aDescription
]

{ #category : 'children' }
StlCmdInit >> run: argv env: env cwd: aDirectory stdout: aLogPathOrNil what: aDescription [
	"With a log path: stdout to the log (created empty first), stderr discarded. Without: Rust leaves the child the
	terminal; here its stdout and stderr are passed to the launcher once it has ended."
	| code out err |
	"Rust creates the log (File::create, else Stdio::null) while it builds the command, before the spawn."
	aLogPathOrNil ifNotNil: [ :p | out := self logFile: p ].
	(StlCommandLine spawnErrorFor: argv first env: env cwd: aDirectory) ifNotNil: [ :why |
		self fail: aDescription , ': ' , why ].
	aLogPathOrNil ifNil: [
		out := StlProcess scratchDir / (StlProcess nextId , '.out').
		err := StlProcess scratchDir / (StlProcess nextId , '.err') ].
	code := [ StlProcess
		run: argv
		env: env
		cwd: aDirectory
		output: out fullName
		stderr: (err ifNil: [ '/dev/null' ] ifNotNil: [ :f | f fullName ])
		timeoutMs: self class noTimeoutMs ]
		ifCurtailed: [ err ifNotNil: [ out ensureDelete. err ensureDelete ] ].
	err ifNotNil: [ self passOn: out to: #outBytes:. self passOn: err to: #errBytes: ].
	code = 0 ifFalse: [ self fail: aDescription , ' failed (' , (StlCommandLine statusText: code) , ')' ]
]

{ #category : 'children' }
StlCmdInit >> logFile: aLogPath [
	"File::create(log).map(Stdio::from).unwrap_or_else(|_| Stdio::null()): the log, created empty, or /dev/null when
	it cannot be created (the child runs all the same)."
	| out |
	out := self file: aLogPath.
	^ [ StlFiles writeBytes: #[] to: out. out ] on: Error do: [ :e | '/dev/null' asFileReference ]
]

{ #category : 'children' }
StlCmdInit >> passOn: aFile to: aSelector [
	| bytes |
	bytes := [ aFile binaryReadStreamDo: [ :s | s upToEnd ] ] on: Error do: [ :e | #[] ].
	aFile ensureDelete.
	cli connection perform: aSelector with: bytes
]

{ #category : 'base image' }
StlCmdInit >> findVm [
	localVm ifNil: [ ^ vm := self vmInPharoDir ifNil: [ self fail: 'Pharo VM not found after download' ] ].
	(StlPosix realpathErrno: (cli absolute: localVm)) ifNotNil: [ :errno | self fail: localVm , ': ' , (StlPosix ioErrorText: errno) ].
	vm := StlPosix realpath: (cli absolute: localVm)
]

{ #category : 'sources' }
StlCmdInit >> writeSources [
	"The template's copy of the sources (home/src) and prepare.st."
	[ cli home writeSourceTreeTo: (self file: (self join: home with: 'src')) ]
		on: Error
		do: [ :e | self fail: e messageText ].
	self write: StlSources prepareSt to: (self file: (self join: home with: 'prepare.st'))
]

{ #category : 'neojson' }
StlCmdInit >> buildNeoJsonImage [
	"Base image + NeoJSON, built once and cached (the marker holds the base image's size). Answers the warning line
	when NeoJSON could not be loaded, else nil."
	| base neoImage marker baseId cached log warning |
	base := self file: (self join: pharoDir with: 'Pharo.image').
	neoImage := self join: pharoDir with: 'neojson.image'.
	marker := self file: (self join: pharoDir with: 'neojson.ok').
	baseId := base isFile ifTrue: [ base size printString ] ifFalse: [ '' ].
	cached := force not and: [ (self file: neoImage) exists
		and: [ ((StlFiles readText: marker) ifNil: [ nil ] ifNotNil: [ :t | t stlTrim ]) = baseId ] ].
	cached ifTrue: [ ^ nil ].
	[ marker isDirectory ifFalse: [ marker ensureDelete ] ] on: Error do: [ :e | nil ].
	[ self copy: base to: (self file: neoImage) ] on: StlError do: [ :e | self fail: e messageText ].
	[ self copy: (self file: (self join: pharoDir with: 'Pharo.changes')) to: (self file: (self join: pharoDir with: 'neojson.changes')) ]
		on: StlError do: [ :e | nil ].
	self write: StlSources neojsonSt to: (self file: (self join: home with: 'neojson.st')).
	self progress: 'stlive: loading NeoJSON (once; cached as ' , neoImage , ') ...'.
	self runVm: { vm. '--headless'. neoImage. 'st'. self join: home with: 'neojson.st' } env: self childEnv log: (self aux: 'neojson.log').
	log := (StlFiles readText: (self file: (self aux: 'neojson.log'))) ifNil: [ '' ].
	warning := (StlJson rustLines: log) detect: [ :l | l includesSubstring: 'stlive: NeoJSON not loaded' ] ifNone: [ nil ].
	warning ifNil: [ [ StlFiles writeText: baseId to: marker ] on: Error do: [ :e | nil ] ].
	^ warning
]

{ #category : 'children' }
StlCmdInit >> runVm: argv env: env log: aLogPath [
	"`let _ = Command::new(vm)...status()`: stdout to the log, stderr discarded, the outcome ignored."
	| out |
	out := self logFile: aLogPath.
	(StlCommandLine spawnErrorFor: argv first env: env cwd: cli cwd) ifNotNil: [ ^ nil ].
	^ StlProcess
		run: argv
		env: env
		cwd: cli cwd
		output: out fullName
		stderr: '/dev/null'
		timeoutMs: self class noTimeoutMs
]

{ #category : 'stlive image' }
StlCmdInit >> buildStLiveImage [
	"(base + NeoJSON) + the StLive package through prepare.st; its log must not report problems."
	| neoImage image changes packagesFile env |
	neoImage := self join: pharoDir with: 'neojson.image'.
	image := self join: pharoDir with: 'stlive.image'.
	[ self copy: (self file: neoImage) to: (self file: image) ] on: StlError do: [ :e | self fail: e messageText ].
	changes := (self file: (self join: pharoDir with: 'neojson.changes')) exists
		ifTrue: [ 'neojson.changes' ]
		ifFalse: [ 'Pharo.changes' ].
	[ self copy: (self file: (self join: pharoDir with: changes)) to: (self file: (self join: pharoDir with: 'stlive.changes')) ]
		on: StlError do: [ :e | nil ].
	self progress: 'stlive: loading the StLive package into the image ...'.
	packagesFile := self join: home with: (isDefault
		ifTrue: [ 'system-packages.txt' ]
		ifFalse: [ 'system-packages-' , version printString , '.txt' ]).
	env := self childEnv.
	env
		at: 'STLIVE_SRC' put: (self join: home with: 'src');
		at: 'STLIVE_PACKAGES_FILE' put: packagesFile;
		at: 'STLIVE_SOURCES_HASH' put: StlHome sourcesHash.
	self
		run: { vm. '--headless'. image. 'st'. self join: home with: 'prepare.st' }
		env: env
		cwd: cli cwd
		stdout: (self aux: 'prepare.log')
		what: 'image preparation'.
	self checkPrepareLog.
	^ image
]

{ #category : 'stlive image' }
StlCmdInit >> checkPrepareLog [
	"A syntax error in the sources must not produce an 'initialised' image without a working server."
	| log bad |
	log := (StlFiles readText: (self file: (self aux: 'prepare.log'))) ifNil: [ ^ self ].
	bad := (StlJson rustLines: log) select: [ :l | self class problemMarkers anySatisfy: [ :m | l includesSubstring: m ] ].
	bad ifEmpty: [ ^ self ].
	self fail: 'loading the StLive package into the image reported problems (see ' , (self aux: 'prepare.log') , '):'
		, String lf , (String lf join: (bad first: (bad size min: 5)))
]

{ #category : 'config' }
StlCmdInit >> remember: anImage [
	"Write config.json (or config-N.json) and answer the result."
	| config |
	config := OrderedDictionary new
		at: 'vm' put: vm;
		at: 'image' put: anImage;
		at: 'pharo' put: version;
		yourself.
	self write: (StlJson string: config)
		to: (self file: (self join: home with: (isDefault ifTrue: [ 'config.json' ] ifFalse: [ 'config-' , version printString , '.json' ]))).
	^ OrderedDictionary new
		at: 'home' put: home;
		at: 'vm' put: vm;
		at: 'template_image' put: anImage;
		at: 'pharo' put: version;
		at: 'default' put: isDefault;
		at: 'next' put: (isDefault ifTrue: [ 'stlive start' ] ifFalse: [ 'stlive start --pharo ' , version printString ]);
		yourself
]
