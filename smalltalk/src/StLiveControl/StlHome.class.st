"
The stlive home of one request (Rust: init::home_dir and the template helpers of init.rs): where the Pharo templates,
the server sources and state-dirs.txt are. It is chosen from the launcher's environment: STLIVE_HOME, else
STLIVE_DIR (an environment that sets only the state directory must never touch ~/.stlive), else $HOME/.stlive.
The home is kept as given (Rust shows it so); a relative one is resolved against the launcher's working directory,
as the Rust CLI's own file calls resolve it against its cwd (never against the control image's).

The server sources (StlSources fileNames) are read from <control home>/server-src, which tools/build-dev.sh (or install.sh) fills from
the repository; their FNV-1a hash is the Rust binary's sources_hash when both are built from the same sources.
"
Class {
	#name : 'StlHome',
	#superclass : 'Object',
	#instVars : [
		'env',
		'dir',
		'cwd'
	],
	#classVars : [
		'SourcesHash'
	],
	#package : 'StLiveControl'
}

{ #category : 'constants' }
StlHome class >> defaultPharo [
	^ 14
]

{ #category : 'constants' }
StlHome class >> supportedPharo [
	^ #( 13 14 )
]

{ #category : 'constants' }
StlHome class >> vmCandidates [
	"platform::vm_candidates"
	^ #( 'pharo-vm/Pharo.app/Contents/MacOS/Pharo' 'pharo-vm/pharo' 'pharo-vm/bin/pharo' 'pharo-vm/Pharo.exe' 'pharo-vm/PharoConsole.exe' )
]

{ #category : 'instance creation' }
StlHome class >> env: aDictionary [
	^ self new setEnv: aDictionary
]

{ #category : 'instance creation' }
StlHome class >> env: aDictionary cwd: aCwdString [
	"The home of a request: relative paths resolve against the launcher's working directory aCwdString."
	^ self new setCwd: aCwdString; setEnv: aDictionary; yourself
]

{ #category : 'initialization' }
StlHome >> setCwd: aString [
	cwd := aString
]

{ #category : 'initialization' }
StlHome >> setEnv: aDictionary [
	| set |
	env := aDictionary.
	set := [ :k | (env at: k ifAbsent: [ nil ]) ifNotNil: [ :v | v stlTrim isEmpty ifTrue: [ nil ] ifFalse: [ v ] ] ].
	dir := (set value: 'STLIVE_HOME') ifNil: [ (set value: 'STLIVE_DIR') ifNil: [ self userHomeJoin: '.stlive' ] ]
]

{ #category : 'initialization' }
StlHome >> cwd: aPathString [
	"The launcher's working directory: relative template paths and the version probe are taken from there."
	cwd := aPathString
]

{ #category : 'accessing' }
StlHome >> userHome [
	"platform::home: $HOME of the caller."
	^ env at: 'HOME' ifAbsent: [ '.' ]
]

{ #category : 'accessing' }
StlHome >> userHomeJoin: aName [
	"platform::home().join(aName): PathBuf::join adds no '/' after a trailing one, and an empty HOME gives the
	relative name."
	^ StlCommandLine join: self userHome with: aName
]

{ #category : 'accessing' }
StlHome >> dirString [
	^ dir
]

{ #category : 'accessing' }
StlHome >> dir [
	^ self resolve: dir
]

{ #category : 'accessing' }
StlHome >> resolve: aPathString [
	"A path as the Rust CLI's file calls reach it: a relative one against the launcher's working directory."
	^ ((aPathString beginsWith: '/') or: [ cwd isNil ])
		ifTrue: [ aPathString asFileReference ]
		ifFalse: [ cwd asFileReference resolveString: aPathString ]
]

{ #category : 'sources' }
StlHome class >> serverSourceRoot [
	"The server sources next to the control image (copied there by tools/build-dev.sh or install.sh)."
	^ FileLocator imageDirectory asFileReference / 'server-src'
]

{ #category : 'sources' }
StlHome class >> sourceFiles [
	"(relative name -> bytes) in the Rust binary's order."
	| root |
	root := self serverSourceRoot.
	^ StlSources fileNames collect: [ :n | n -> (root resolveString: n) binaryReadStream upToEnd ]
]

{ #category : 'sources' }
StlHome class >> serveSt [
	"init::serve_st"
	^ StlSources upgradeSt , StlSources serveBodySt
]

{ #category : 'sources' }
StlHome class >> runSt [
	"init::run_st"
	^ StlSources upgradeSt , StlSources runBodySt
]

{ #category : 'sources' }
StlHome class >> sourcesHash [
	"init::sources_hash: FNV-1a (64 bit, hex) over every source (name, content) and the scripts."
	^ SourcesHash ifNil: [ SourcesHash := self computeSourcesHash ]
]

{ #category : 'sources' }
StlHome class >> resetSourcesHash [
	SourcesHash := nil
]

{ #category : 'sources' }
StlHome class >> computeSourcesHash [
	| h mask feed |
	h := 16rcbf29ce484222325.
	mask := 16rFFFFFFFFFFFFFFFF.
	feed := [ :bytes | bytes do: [ :b | h := ((h bitXor: b) * 16r100000001b3) bitAnd: mask ] ].
	self sourceFiles do: [ :each |
		feed value: each key utf8Encoded.
		feed value: each value ].
	feed value: StlSources prepareSt utf8Encoded.
	feed value: StlSources neojsonSt utf8Encoded.
	feed value: self serveSt utf8Encoded.
	feed value: self runSt utf8Encoded.
	^ (h printStringBase: 16 length: 16 padded: true) asLowercase
]

{ #category : 'sources' }
StlHome >> sourcesDir [
	^ self dir / ('src-' , self class sourcesHash)
]

{ #category : 'sources' }
StlHome >> sourcesDirString [
	"init::sources_dir as Rust shows it: home.join(src-<hash>) on the home as given (relative stays relative)."
	^ StlCommandLine join: dir with: 'src-' , self class sourcesHash
]

{ #category : 'sources' }
StlHome >> writeSourceTreeTo: aDirectory [
	self class sourceFiles do: [ :each |
		| f |
		f := aDirectory resolveString: each key.
		StlFiles ensureDirectory: f parent.
		StlFiles writeBytes: each value to: f ]
]

{ #category : 'sources' }
StlHome >> writeSources [
	"init::write_sources: the tree is filled under a temporary name and renamed into place; an existing one is kept.
	Answers the directory as a path string, as Rust's PathBuf shows it."
	| target tmp |
	target := self sourcesDir.
	target isDirectory ifTrue: [ ^ self sourcesDirString ].
	StlFiles ensureDirectory: self dir.
	"Rust: <name>.tmp-<process id>, the CLI's pid (the launcher's)"
	tmp := self dir / (target basename , '.tmp-' , ((env ifNotNil: [ env at: 'STL_CLIENT_PID' ifAbsent: [ nil ] ]) ifNil: [ StlProcess nextId ])).
	StlFiles deleteTree: tmp.
	[ self writeSourceTreeTo: tmp ] on: Error do: [ :e | StlFiles deleteTree: tmp. e pass ].
	(StlPosix rename: tmp fullName to: target fullName) ifNotNil: [ :errno |
		"another process put its complete tree there first; else Err(format!(""{}: {}"", dir.display(), e))"
		target isDirectory ifFalse: [
			^ StlError code: 'io' message: self sourcesDirString , ': ' , (StlPosix ioErrorText: errno) exit: 1 ].
		StlFiles deleteTree: tmp ].
	^ self sourcesDirString
]

{ #category : 'templates' }
StlHome >> readJson: aFileReference [
	^ (StlFiles readText: aFileReference) ifNotNil: [ :t | [ StlJson readStrict: t ] on: Error do: [ :e | nil ] ]
]

{ #category : 'templates' }
StlHome >> templateFrom: aDictionary [
	"init::template_from: vm, image and version (a config without a pharo key is detected now)."
	| vm image version |
	(aDictionary isDictionary) ifFalse: [ ^ nil ].
	vm := aDictionary at: 'vm' ifAbsent: [ nil ].
	image := aDictionary at: 'image' ifAbsent: [ nil ].
	(vm isString and: [ image isString ]) ifFalse: [ ^ nil ].
	version := aDictionary at: 'pharo' ifAbsent: [ nil ].
	version isInteger ifFalse: [ version := self detectVersionVm: vm image: image ].
	version ifNil: [ ^ nil ].
	^ StlTemplate vm: vm image: image version: version
]

{ #category : 'templates' }
StlHome >> defaultTemplate [
	^ (self readJson: self dir / 'config.json') ifNotNil: [ :c | self templateFrom: c ]
]

{ #category : 'templates' }
StlHome >> template: aVersionOrNil [
	"init::template: the default one when it is that version, else config-N.json."
	| default |
	default := self defaultTemplate.
	aVersionOrNil ifNil: [ ^ default ].
	(default notNil and: [ default version = aVersionOrNil ]) ifTrue: [ ^ default ].
	^ (self readJson: self dir / ('config-' , aVersionOrNil printString , '.json'))
		ifNotNil: [ :c | (self templateFrom: c) ifNotNil: [ :t | t version = aVersionOrNil ifTrue: [ t ] ifFalse: [ nil ] ] ]
]

{ #category : 'templates' }
StlHome >> systemPackages: aVersionOrNil [
	"init::system_packages: the package names of a pristine image (written by init), or nil."
	| default file text |
	default := self defaultTemplate.
	file := (aVersionOrNil notNil and: [ default notNil and: [ default version ~= aVersionOrNil ] ])
		ifTrue: [ self dir / ('system-packages-' , aVersionOrNil printString , '.txt') ]
		ifFalse: [ self dir / 'system-packages.txt' ].
	text := StlFiles readText: file.
	text ifNil: [ ^ nil ].
	^ ((StlJson rustLines: text) collect: [ :l | l stlTrim ]) reject: [ :l | l isEmpty ]
]

{ #category : 'versions' }
StlHome class >> majorAfterPharo: aString [
	"The digits after 'Pharo', when a '.' follows them (PharoNN.x-....sources, 'Pharo13.1.0')."
	| i j digits |
	i := aString findString: 'Pharo'.
	i = 0 ifTrue: [ ^ nil ].
	i := i + 5.
	j := i.
	[ j <= aString size and: [ (aString at: j) between: $0 and: $9 ] ] whileTrue: [ j := j + 1 ].
	digits := aString copyFrom: i to: j - 1.
	(digits notEmpty and: [ j <= aString size and: [ (aString at: j) = $. ] ]) ifFalse: [ ^ nil ].
	^ digits asInteger
]

{ #category : 'versions' }
StlHome class >> sourcesVersionIn: aDirectory [
	"The Pharo major version of a directory's PharoNN.x-....sources files when they all agree, else nil."
	| d versions |
	d := aDirectory asFileReference.
	d isDirectory ifFalse: [ ^ nil ].
	versions := ((d children collect: [ :e | e basename ])
		select: [ :n | (n beginsWith: 'Pharo') and: [ n endsWith: '.sources' ] ]
		thenCollect: [ :n | self majorAfterPharo: n ]) reject: [ :v | v isNil ].
	versions := versions asSet.
	^ versions size = 1 ifTrue: [ versions anyOne ] ifFalse: [ nil ]
]

{ #category : 'versions' }
StlHome class >> detectVersionVm: aVm image: anImage [
	"init::detect_version with the control image's own environment and working directory (prefer
	detectVersionVm:image:env:cwd:, which gives the probe the caller's)."
	^ self detectVersionVm: aVm image: anImage env: nil cwd: nil
]

{ #category : 'versions' }
StlHome >> detectVersionVm: aVm image: anImage [
	"init::detect_version as the launcher would run it: its environment, its working directory."
	^ self class detectVersionVm: aVm image: anImage env: (StlProcess childEnvironment: env) cwd: cwd
]

{ #category : 'versions' }
StlHome class >> detectVersionVm: aVm image: anImage env: envDict cwd: aCwd [
	"init::detect_version: the sources file next to the image, then above the VM (up to 6 levels, Path::ancestors of
	the path as given), last a bounded `printVersion --release` run (stdout only, decoded lossily) with the caller's
	environment, working directory and umask. Relative paths are the caller's (aCwd)."
	| dir file out |
	dir := aCwd ifNil: [ FileSystem workingDirectory fullName ].
	file := [ :p | StlCommandLine resolve: p cwd: dir ].
	(self pathParent: anImage) ifNotNil: [ :d | d isEmpty ifFalse: [ (self sourcesVersionIn: (file value: d)) ifNotNil: [ :v | ^ v ] ] ].
	((self pathAncestors: aVm) allButFirst first: (((self pathAncestors: aVm) size - 1) min: 6)) do: [ :up |
		up isEmpty ifFalse: [ (self sourcesVersionIn: (file value: up)) ifNotNil: [ :v | ^ v ] ] ].
	(StlCommandLine spawnErrorFor: aVm env: (envDict ifNil: [ Dictionary new ]) cwd: dir) ifNotNil: [ ^ nil ].
	out := StlProcess
		stdoutOf: { aVm. '--headless'. anImage. 'printVersion'. '--release' }
		env: envDict
		cwd: dir
		timeoutMs: 30000.
	^ out ifNotNil: [ self versionInOutput: out ]
]

{ #category : 'versions' }
StlHome class >> versionInOutput: aString [
	"The first line that starts with 'NN.' or holds 'PharoNN.'."
	(StlJson rustLines: aString) do: [ :line |
		| l j |
		l := line stlTrim.
		j := 1.
		[ j <= l size and: [ (l at: j) between: $0 and: $9 ] ] whileTrue: [ j := j + 1 ].
		(j > 1 and: [ j <= l size and: [ (l at: j) = $. ] ])
			ifTrue: [ ^ (l copyFrom: 1 to: j - 1) asInteger ].
		(self majorAfterPharo: l) ifNotNil: [ :v | ^ v ] ].
	^ nil
]

{ #category : 'versions' }
StlHome class >> pathParent: aPath [
	"Path::parent as a string: '' for a bare file name, nil for '/' and ''."
	| p i |
	p := aPath.
	[ p size > 1 and: [ p last = $/ ] ] whileTrue: [ p := p allButLast ].
	(p isEmpty or: [ p = '/' ]) ifTrue: [ ^ nil ].
	i := p lastIndexOf: $/.
	i = 0 ifTrue: [ ^ '' ].
	i = 1 ifTrue: [ ^ '/' ].
	p := p first: i - 1.
	[ p size > 1 and: [ p last = $/ ] ] whileTrue: [ p := p allButLast ].
	^ p
]

{ #category : 'versions' }
StlHome class >> pathAncestors: aPath [
	"Path::ancestors: the path itself, then each parent."
	| out p |
	out := OrderedCollection new.
	p := aPath.
	[ p notNil ] whileTrue: [
		out add: p.
		p := self pathParent: p ].
	^ out
]

{ #category : 'starting' }
StlHome class >> stServeArgs: aVersion script: aPath [
	"init::st_serve_args: `st script`, plus --no-quit before Pharo 14."
	^ aVersion < 14
		ifTrue: [ { 'st'. aPath. '--no-quit' } ]
		ifFalse: [ { 'st'. aPath } ]
]

{ #category : 'starting' }
StlHome class >> instanceImage: aTemplateImage dir: aDirectory name: aName [
	"init::instance_image: the instance's own copy of the template image (kept when it exists), with the changes
	file and a link to each sources file. Answers the image path string."
	| dest tmpl |
	dest := aDirectory asFileReference / (aName , '.image').
	dest exists ifTrue: [ ^ dest fullName ].
	tmpl := aTemplateImage asFileReference.
	StlFiles ensureDirectory: dest parent.
	StlFiles copy: tmpl to: dest.
	(tmpl withExtension: 'changes') isFile ifTrue: [ [ StlFiles copy: (tmpl withExtension: 'changes') to: (dest withExtension: 'changes') ] on: StlError do: [ :e | nil ] ].
	tmpl parent children do: [ :e |
		(e basename endsWith: '.sources') ifTrue: [
			| link |
			link := dest parent / e basename.
			link exists ifFalse: [ StlFiles symlink: e to: link ] ] ].
	^ dest fullName
]

{ #category : 'state dirs' }
StlHome >> stateDirsFile [
	"main::state_dirs_file: <STLIVE_HOME>/state-dirs.txt; none with only STLIVE_DIR; else ~/.stlive/state-dirs.txt."
	| set |
	set := [ :k | (env at: k ifAbsent: [ nil ]) ifNotNil: [ :v | v stlTrim isEmpty ifTrue: [ nil ] ifFalse: [ v ] ] ].
	(set value: 'STLIVE_HOME') ifNotNil: [ :h | ^ (self resolve: h) / 'state-dirs.txt' ].
	(set value: 'STLIVE_DIR') ifNotNil: [ ^ nil ].
	^ (self resolve: (self userHomeJoin: '.stlive')) / 'state-dirs.txt'
]

{ #category : 'state dirs' }
StlHome >> rememberStateDir: aDirectory [
	"main::remember_state_dir: append it to state-dirs.txt (keeping only the remembered dirs that still exist)."
	| abs file known kept text |
	abs := StlPosix absolute: aDirectory asFileReference fullName.
	file := self stateDirsFile ifNil: [ ^ self ].
	known := (StlFiles readText: file) ifNil: [ '' ].
	((StlJson rustLines: known) anySatisfy: [ :l | l = abs ]) ifTrue: [ ^ self ].
	kept := (StlJson rustLines: known) select: [ :l | l notEmpty and: [ l asFileReference isDirectory ] ].
	text := String streamContents: [ :s |
		kept do: [ :l | s nextPutAll: l ] separatedBy: [ s lf ].
		kept ifNotEmpty: [ s lf ].
		s nextPutAll: abs; lf ].
	[ file parent exists ifTrue: [ StlFiles writeText: text to: file ] ] on: Error do: [ :e | nil ]
]

{ #category : 'state dirs' }
StlHome >> otherStateDirsThan: currentPath cwd: aCwd [
	"main::other_state_dirs: every .stlive above the working directory and the remembered ones, canonical, existing,
	not the current one, each once."
	| current dirs cur out |
	current := StlPosix absolute: currentPath.
	dirs := OrderedCollection new.
	cur := (aCwd ifNil: [ '/' ]) asFileReference.
	[ dirs add: (cur / '.stlive') fullName.
	cur isRoot ] whileFalse: [ cur := cur parent ].
	self stateDirsFile ifNotNil: [ :f | (StlFiles readText: f) ifNotNil: [ :t | dirs addAll: (StlJson rustLines: t) ] ].
	out := OrderedCollection new.
	dirs do: [ :d |
		| a |
		a := StlPosix absolute: d.
		(a ~= current and: [ a asFileReference isDirectory and: [ (out includes: a) not ] ]) ifTrue: [ out add: a ] ].
	^ out
]
