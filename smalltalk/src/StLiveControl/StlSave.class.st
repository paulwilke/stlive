"
`save` and `drift`, ported from the Rust client (src/save.rs: plan, drift; src/main.rs: save_changes, drift_cmd,
verify_packages, package_folders, the baseline checks). The control image reads and writes the Tonel files; the work
image only answers changes.pending, changes.mark_saved, package.methods and image.info.

Paths in reports are spelled as the user gave --dir (like Rust's Path::join and display); files are opened relative
to the launcher's working directory.
"
Class {
	#name : 'StlSave',
	#superclass : 'Object',
	#instVars : [
		'cli',
		'cwd',
		'dir',
		'umask',
		'lastBreath'
	],
	#package : 'StLiveControl'
}

{ #category : 'instance creation' }
StlSave class >> cli: aCli cwd: aPath dir: aDirString [
	^ self new setCli: aCli cwd: aPath dir: aDirString
]

{ #category : 'initialization' }
StlSave >> setCli: aCli cwd: aPath dir: aDirString [
	cli := aCli.
	cwd := aPath.
	dir := aDirString.
	umask := 8r022
]

{ #category : 'initialization' }
StlSave >> umask: anInteger [
	"The launcher's umask: new files and folders get the modes Rust's fs::write / create_dir_all would give them."
	umask := anInteger
]

{ #category : 'scheduling' }
StlSave >> breathe [
	"Let the VM look at its sockets. It notices socket events only when the idle process runs, which a busy process
	never lets happen, whatever its priority: without this, a long save keeps every other command from being accepted.
	Sleeps 1 ms after about every 20 ms of work."
	| now |
	now := Time millisecondClockValue.
	lastBreath ifNil: [ lastBreath := now ].
	now - lastBreath >= 20 ifTrue: [
		(Delay forMilliseconds: 1) wait.
		lastBreath := Time millisecondClockValue ]
]

{ #category : 'paths' }
StlSave >> join: aPath with: aName [
	"Rust Path::join for a relative name."
	aPath isEmpty ifTrue: [ ^ aName ].
	^ aPath last = $/ ifTrue: [ aPath , aName ] ifFalse: [ aPath , '/' , aName ]
]

{ #category : 'paths' }
StlSave >> ref: aDisplayPath [
	^ (aDisplayPath beginsWith: '/')
		ifTrue: [ aDisplayPath asFileReference ]
		ifFalse: [ cwd asFileReference resolveString: aDisplayPath ]
]

{ #category : 'files' }
StlSave >> read: aDisplayPath [
	"The file's text, or nil when it cannot be read (Rust read_to_string)."
	| f |
	f := self ref: aDisplayPath.
	f isFile ifFalse: [ ^ nil ].
	^ [ StlUtf8 decode: (f binaryReadStreamDo: [ :s | s upToEnd ]) ] on: Error do: [ :e | nil ]
]

{ #category : 'files' }
StlSave >> write: aString to: aDisplayPath [
	"In place, like Rust's fs::write: an existing file keeps its mode, a symlink is written through, and a file that may
	not be written is an error (never deleted and recreated)."
	| f created stream |
	f := self ref: aDisplayPath.
	self ensureDirectory: f parent.
	created := f exists not.
	stream := [ (File named: f fullName) openForWrite ]
		on: Error
		do: [ :e | ^ StlError code: 'save_failed' message: aDisplayPath , ': Permission denied (os error 13)' exit: 1 ].
	[ [ stream truncate.
	stream nextPutAll: aString utf8Encoded ]
		on: Error
		do: [ :e | ^ StlError code: 'save_failed' message: aDisplayPath , ': ' , e messageText asString exit: 1 ] ]
		ensure: [ stream close ].
	created ifTrue: [ StlPosix chmod: f fullName mode: (8r666 bitAnd: umask bitInvert) ]
]

{ #category : 'files' }
StlSave >> ensureDirectory: aReference [
	"Rust create_dir_all: missing folders are created with the launcher's umask."
	| missing d |
	missing := OrderedCollection new.
	d := aReference.
	[ d exists ] whileFalse: [ missing addFirst: d. d := d parent ].
	missing do: [ :each |
		[ each createDirectory ] on: Error do: [ :e | ^ StlError code: 'save_failed' message: 'Permission denied (os error 13)' exit: 1 ].
		StlPosix chmod: each fullName mode: (8r777 bitAnd: umask bitInvert) ]
]

{ #category : 'files' }
StlSave >> exists: aDisplayPath [
	^ (self ref: aDisplayPath) exists
]

{ #category : 'files' }
StlSave >> entriesOf: aDisplayPath [
	"Names in a directory, in byte order (Rust read_dir order is unspecified; sorted is stable)."
	| d |
	d := self ref: aDisplayPath.
	d isDirectory ifFalse: [ ^ #() ].
	^ (d children collect: [ :c | c basename ]) asArray sort: [ :a :b | StlTonel before: a than: b ]
]

{ #category : 'files' }
StlSave >> isDirectory: aDisplayPath [
	^ (self ref: aDisplayPath) isDirectory
]

{ #category : 'tonel' }
StlSave >> detectSymbolStyle [
	"true: old symbol style (#name : #Foo); false: string style. Looks at dir and its package folders."
	| folders |
	folders := OrderedCollection with: dir.
	(self entriesOf: dir) do: [ :n | (self isDirectory: (self join: dir with: n)) ifTrue: [ folders add: (self join: dir with: n) ] ].
	folders do: [ :folder |
		(self entriesOf: folder) do: [ :n |
			(n endsWith: '.class.st') ifTrue: [
				(self read: (self join: folder with: n)) ifNotNil: [ :t |
					(t includesSubstring: '#name : #') ifTrue: [ ^ true ].
					(t includesSubstring: '#name : ''') ifTrue: [ ^ false ] ] ] ] ].
	^ false
]

{ #category : 'tonel' }
StlSave >> isTrait: aChange in: aPkgDir [
	^ (StlTonel string: aChange at: 'class_kind')
		ifNil: [ self exists: (self join: aPkgDir with: ((StlTonel string: aChange at: 'class_name') ifNil: [ '' ]) , '.trait.st') ]
		ifNotNil: [ :k | k = 'trait' ]
]

{ #category : 'plan' }
StlSave >> plan: changes package: aPackage dryRun: dryRun [
	"Answer {report. marked indexes. conflicts}; writes the files unless dryRun. Signals StlError save_failed."
	| pkgDir symbolStyle marked classDefs methods first conflicts stats contents load methodKeys report |
	pkgDir := self join: dir with: aPackage.
	symbolStyle := self detectSymbolStyle.
	marked := OrderedCollection new.
	classDefs := OrderedCollection new.
	methods := Dictionary new.
	first := Dictionary new.
	conflicts := OrderedCollection new.
	changes do: [ :c |
		| kind |
		marked add: ((c at: 'index' ifAbsent: [ nil ]) in: [ :v | (v isInteger and: [ v >= 0 ]) ifTrue: [ v ] ifFalse: [ 0 ] ]).
		kind := (StlTonel string: c at: 'kind') ifNil: [ '' ].
		kind = 'class-create' ifTrue: [
			classDefs removeAllSuchThat: [ :x | (x at: 'class_name' ifAbsent: [ nil ]) = (c at: 'class_name' ifAbsent: [ nil ]) ].
			classDefs add: c ].
		(kind = 'method-compile' or: [ kind = 'method-remove' ]) ifTrue: [
			| key |
			key := Array
				with: ((StlTonel string: c at: 'class_name') ifNil: [ '' ])
				with: ((StlTonel string: c at: 'side') ifNil: [ 'instance' ])
				with: ((StlTonel string: c at: 'selector') ifNil: [ '' ]).
			first at: key ifAbsentPut: [ c ].
			methods at: key put: c ] ].
	stats := Dictionary new.
	contents := Dictionary new.
	load := [ :path |
		(contents includesKey: path)
			ifTrue: [ true ]
			ifFalse: [ (self read: path) ifNil: [ false ] ifNotNil: [ :t | contents at: path put: t. true ] ] ].
	classDefs do: [ :c |
		| name path |
		name := (StlTonel string: c at: 'class_name') ifNil: [ '' ].
		path := self join: pkgDir with: name , '.' , ((self isTrait: c in: pkgDir) ifTrue: [ 'trait' ] ifFalse: [ 'class' ]) , '.st'.
		(self exists: path)
			ifTrue: [
				| text |
				text := (self read: path) ifNil: [ ^ StlError code: 'save_failed' message: path , ': cannot be read' exit: 1 ].
				(StlTonel patchClassDefinition: text with: c style: symbolStyle package: aPackage) ifNotNil: [ :updated |
					contents at: path put: updated.
					((stats at: path ifAbsentPut: [ self newStats ]) at: #replaced) add: name , ' (class definition)' ] ]
			ifFalse: [
				contents at: path put: (StlTonel renderClass: c style: symbolStyle package: aPackage).
				(stats at: path ifAbsentPut: [ self newStats ]) at: #created put: true ] ].
	methodKeys := methods keys asArray sort: [ :a :b | StlTonel keyBefore: a than: b ].
	methodKeys do: [ :key |
		| c className side selector extension isATrait kind file header existed text blocks found label st newText |
		self breathe.
		c := methods at: key.
		className := key first.
		side := key second.
		selector := key third.
		extension := (StlTonel string: c at: 'class_package') ~= aPackage.
		isATrait := self isTrait: c in: pkgDir.
		kind := extension ifTrue: [ 'extension' ] ifFalse: [ isATrait ifTrue: [ 'trait' ] ifFalse: [ 'class' ] ].
		file := self join: pkgDir with: className , '.' , kind , '.st'.
		header := side = 'class' ifTrue: [ StlTonel classSideHeader: className trait: isATrait ] ifFalse: [ className ].
		existed := load value: file.
		existed ifFalse: [
			extension ifFalse: [
				^ StlError code: 'save_failed' message: file , ' is not on disk (' , kind , ' ' , className , ' has no file in ' , pkgDir
					, '). Create it through `class create` first or check --dir.' exit: 1 ].
			contents at: file put: 'Extension { #name : ' , (StlTonel sym: className style: symbolStyle) , ' }' , StlTonel lf.
			(stats at: file ifAbsentPut: [ self newStats ]) at: #created put: true ].
		text := contents at: file.
		blocks := StlTonel methodBlocks: text.
		found := blocks detect: [ :b | b third = header and: [ b fourth = selector ] ] ifNone: [ nil ].
		label := header , '>>' , selector.
		(existed and: [ ((stats at: file ifAbsent: [ nil ]) ifNil: [ false ] ifNotNil: [ :s | s at: #created ]) not ]) ifTrue: [
			| theirs base ours problem |
			theirs := StlTonel sourceOf: header selector: selector blocks: blocks in: text.
			base := StlTonel string: (first at: key) at: 'old_source'.
			ours := (c at: 'kind') = 'method-remove' ifTrue: [ nil ] ifFalse: [ StlTonel string: c at: 'new_source' ].
			problem := StlTonel conflictBase: base ours: ours theirs: theirs.
			problem ifNotNil: [
				conflicts add: (OrderedDictionary new
					at: 'method' put: label;
					at: 'class' put: className;
					at: 'side' put: side;
					at: 'selector' put: selector;
					at: 'file' put: file;
					at: 'problem' put: problem;
					yourself) ] ].
		st := stats at: file ifAbsentPut: [ self newStats ].
		(c at: 'kind') = 'method-remove'
			ifTrue: [
				newText := found
					ifNil: [ text ]
					ifNotNil: [
						(st at: #removed) add: label.
						(text first: found first - 1) , (text allButFirst: found second - 1) ] ]
			ifFalse: [
				| block |
				block := StlTonel
					renderMethod: header
					protocol: ((StlTonel string: c at: 'protocol') ifNil: [ 'as yet unclassified' ])
					source: ((StlTonel string: c at: 'new_source') ifNil: [ '' ])
					style: symbolStyle.
				newText := found
					ifNotNil: [
						| gap |
						(st at: #replaced) add: label.
						"keep the original separation: the block ends where the next one starts"
						gap := found second <= text size ifTrue: [ StlTonel lf ] ifFalse: [ '' ].
						(text first: found first - 1) , block , gap , (text allButFirst: found second - 1) ]
					ifNil: [
						(st at: #added) add: label.
						text stlTrimRight , StlTonel lf , StlTonel lf , block ] ].
		contents at: file put: newText ].
	report := OrderedCollection new.
	(contents keys asArray sort: [ :a :b | StlTonel before: a than: b ]) do: [ :path |
		| st |
		st := stats at: path ifAbsent: [ nil ].
		dryRun ifFalse: [
			| pkgFile |
			pkgFile := self join: pkgDir with: 'package.st'.
			(self exists: pkgFile) ifFalse: [
				self write: 'Package { #name : ' , (StlTonel sym: aPackage style: symbolStyle) , ' }' , StlTonel lf to: pkgFile ].
			self write: (contents at: path) stlTrimRight , StlTonel lf to: path ].
		report add: (OrderedDictionary new
			at: 'file' put: path;
			at: 'created' put: (st ifNil: [ false ] ifNotNil: [ st at: #created ]);
			at: 'added' put: (st ifNil: [ #() ] ifNotNil: [ (st at: #added) asArray ]);
			at: 'replaced' put: (st ifNil: [ #() ] ifNotNil: [ (st at: #replaced) asArray ]);
			at: 'removed' put: (st ifNil: [ #() ] ifNotNil: [ (st at: #removed) asArray ]);
			yourself) ].
	^ Array with: report with: marked with: conflicts
]

{ #category : 'plan' }
StlSave >> newStats [
	^ Dictionary new
		at: #created put: false;
		at: #added put: OrderedCollection new;
		at: #replaced put: OrderedCollection new;
		at: #removed put: OrderedCollection new;
		yourself
]

{ #category : 'drift' }
StlSave >> drift: image package: aPackage [
	"Compare the methods (and class definitions) the image has for a package with the Tonel files."
	| pkgDir inFiles fileClasses fileTraits fileDefinitions inImage label sortedKeys missingInFiles missingInImage different
	  imageClasses fileBehaviors classesMissingInFiles classesMissingInImage definitions definitionsDifferent compared ok names |
	pkgDir := self join: dir with: aPackage.
	inFiles := Dictionary new.
	fileClasses := OrderedCollection new.
	fileTraits := OrderedCollection new.
	fileDefinitions := Dictionary new.
	(self entriesOf: pkgDir) do: [ :name |
		self breathe.
		(name endsWith: '.class.st') ifTrue: [ fileClasses add: (name allButLast: 9) ].
		(name endsWith: '.trait.st') ifTrue: [ fileTraits add: (name allButLast: 9) ].
		((name endsWith: '.class.st') or: [ (name endsWith: '.trait.st') or: [ name endsWith: '.extension.st' ] ]) ifTrue: [
			(self read: (self join: pkgDir with: name)) ifNotNil: [ :t |
				(name endsWith: '.extension.st') ifFalse: [
					(StlTonel definitionSpan: t) ifNotNil: [ :span |
						fileDefinitions at: (name copyUpTo: $.) put: (t copyFrom: span first to: span second - 1) ] ].
				(StlTonel parseMethods: t) do: [ :m |
					| cs |
					cs := StlTonel splitHeader: m first.
					inFiles at: cs first , '|' , cs second , '|' , m second put: m third ] ] ] ].
	inImage := Dictionary new.
	((image at: 'methods' ifAbsent: [ #() ]) ifNil: [ #() ]) do: [ :m |
		inImage
			at: ((StlTonel string: m at: 'class') ifNil: [ '' ]) , '|' , ((StlTonel string: m at: 'side') ifNil: [ 'instance' ]) , '|' , ((StlTonel string: m at: 'selector') ifNil: [ '' ])
			put: ((StlTonel string: m at: 'source') ifNil: [ '' ]) ].
	label := [ :k |
		| p |
		p := k splitOn: $|.
		p second = 'class' ifTrue: [ p first , ' class>>' , p third ] ifFalse: [ p first , '>>' , p third ] ].
	sortedKeys := [ :d | d keys asArray sort: [ :a :b | StlTonel before: a than: b ] ].
	missingInFiles := ((sortedKeys value: inImage) reject: [ :k | inFiles includesKey: k ]) collect: label.
	missingInImage := ((sortedKeys value: inFiles) reject: [ :k | inImage includesKey: k ]) collect: label.
	different := ((sortedKeys value: inImage) select: [ :k |
		(inFiles includesKey: k) and: [ (StlTonel normalise: (inFiles at: k)) ~= (StlTonel normalise: (inImage at: k)) ] ]) collect: label.
	names := [ :key | (((image at: key ifAbsent: [ #() ]) ifNil: [ #() ]) select: [ :c | c isString ]) asOrderedCollection ].
	imageClasses := (names value: 'classes') , (names value: 'traits').
	fileBehaviors := fileClasses , fileTraits.
	classesMissingInFiles := imageClasses reject: [ :c | fileBehaviors includes: c ].
	classesMissingInImage := fileBehaviors reject: [ :c | imageClasses includes: c ].
	definitions := image at: 'definitions' ifAbsent: [ nil ].
	definitionsDifferent := OrderedCollection new.
	(definitions ifNil: [ #() ]) do: [ :d |
		| name |
		name := (StlTonel string: d at: 'name') ifNil: [ '' ].
		(fileDefinitions at: name ifAbsent: [ nil ]) ifNotNil: [ :block |
			(StlTonel definitionDifferences: block with: d) do: [ :diff |
				definitionsDifferent add: (OrderedDictionary new
					at: 'class' put: name;
					at: 'field' put: diff first;
					at: 'image' put: diff second;
					at: 'files' put: diff third;
					yourself) ] ] ].
	compared := OrderedCollection with: 'method sources' with: 'class and trait names'.
	definitions ifNotNil: [ compared add: 'superclass, trait composition and variable names of each class' ].
	ok := missingInFiles isEmpty and: [ missingInImage isEmpty and: [ different isEmpty and: [ classesMissingInFiles isEmpty
		and: [ classesMissingInImage isEmpty and: [ definitionsDifferent isEmpty ] ] ] ] ].
	^ OrderedDictionary new
		at: 'package' put: aPackage;
		at: 'ok' put: ok;
		at: 'compared' put: compared asArray;
		at: 'not_compared' put: #('class comments' 'method protocols' 'slot and class-variable definitions beyond their names' 'behaviour (run the tests: test run --fresh)');
		at: 'definitions_different' put: definitionsDifferent asArray;
		at: 'methods_in_image' put: inImage size;
		at: 'methods_in_files' put: inFiles size;
		at: 'missing_in_files' put: missingInFiles asArray;
		at: 'missing_in_image' put: missingInImage asArray;
		at: 'different' put: different asArray;
		at: 'classes_missing_in_files' put: classesMissingInFiles asArray;
		at: 'classes_missing_in_image' put: classesMissingInImage asArray;
		yourself
]

{ #category : 'packages' }
StlSave >> packageFolders [
	"Folders below dir that hold Tonel files, sorted."
	^ ((self entriesOf: dir) select: [ :n |
		| p |
		p := self join: dir with: n.
		(self isDirectory: p) and: [ (self entriesOf: p) anySatisfy: [ :f | f endsWith: '.st' ] ] ]) asArray
]

{ #category : 'packages' }
StlSave >> verifyPackages: packages [
	^ (packages collect: [ :p |
		| r |
		r := cli call: 'package.methods' args: (OrderedDictionary new at: 'package' put: p; yourself) timeout: 120.
		(r at: 'ok' ifAbsent: [ false ]) == true
			ifTrue: [ self drift: (r at: 'result') package: p ]
			ifFalse: [
				(((r at: 'error' ifAbsent: [ nil ]) ifNil: [ Dictionary new ]) at: 'code' ifAbsent: [ nil ]) = 'unknown_package'
					ifTrue: [ OrderedDictionary new
						at: 'package' put: p;
						at: 'ok' put: true;
						at: 'note' put: 'folder exists but the package is not loaded in the image; nothing to compare';
						yourself ]
					ifFalse: [ OrderedDictionary new
						at: 'package' put: p;
						at: 'ok' put: false;
						at: 'error' put: (r at: 'error' ifAbsent: [ nil ]);
						yourself ] ] ]) asArray
]

{ #category : 'packages' }
StlSave >> baselineListedPackages: aSource [
	"Package names a BaselineOf source lists with package: '<name>'."
	| names i key |
	names := Set new.
	key := 'package:'.
	i := 1.
	[ (i := aSource findString: key startingAt: i) > 0 ] whileTrue: [
		| wordStart tail |
		wordStart := i = 1 or: [ ((aSource at: i - 1) isAlphaNumeric or: [ (aSource at: i - 1) = $_ ]) not ].
		tail := (aSource allButFirst: i + key size - 1) stlTrimLeft.
		(wordStart and: [ tail notEmpty and: [ tail first = $' ] ]) ifTrue: [
			| end |
			end := tail indexOf: $' startingAt: 2.
			end > 0 ifTrue: [ names add: (tail copyFrom: 2 to: end - 1) ] ].
		i := i + key size ].
	^ names asArray sort: [ :a :b | StlTonel before: a than: b ]
]

{ #category : 'packages' }
StlSave >> packagesMissingInFiles [
	| listedBy folders info loaded |
	listedBy := Dictionary new.
	((self entriesOf: dir) select: [ :n | (n beginsWith: 'BaselineOf') and: [ self isDirectory: (self join: dir with: n) ] ]) do: [ :folder |
		| listed |
		listed := Set new.
		((self entriesOf: (self join: dir with: folder)) select: [ :f | f endsWith: '.st' ]) do: [ :f |
			(self read: (self join: (self join: dir with: folder) with: f)) ifNotNil: [ :t | listed addAll: (self baselineListedPackages: t) ] ].
		listed do: [ :p | (listedBy at: p ifAbsentPut: [ OrderedCollection new ]) add: folder ] ].
	folders := self packageFolders.
	(listedBy keys allSatisfy: [ :p | folders includes: p ]) ifTrue: [ ^ #() ].
	info := cli call: 'image.info' args: OrderedDictionary new timeout: 120.
	loaded := ((((info at: 'result' ifAbsent: [ Dictionary new ]) ifNil: [ Dictionary new ]) at: 'loaded_packages' ifAbsent: [ #() ]) ifNil: [ #() ])
		collect: [ :p | p isDictionary ifTrue: [ p at: 'name' ifAbsent: [ nil ] ] ifFalse: [ nil ] ].
	^ ((listedBy keys asArray sort: [ :a :b | StlTonel before: a than: b ])
		select: [ :p | (folders includes: p) not and: [ loaded includes: p ] ])
		collect: [ :p | OrderedDictionary new at: 'package' put: p; at: 'listed_by' put: (listedBy at: p) asArray; yourself ]
]

{ #category : 'commands' }
StlSave >> driftPackage: aPackageOrNil all: all [
	"Answer {response dictionary. exit code}."
	| packages reports missing ok result |
	packages := (aPackageOrNil notNil and: [ all not ])
		ifTrue: [ Array with: aPackageOrNil ]
		ifFalse: [
			(aPackageOrNil isNil and: [ all ])
				ifTrue: [ self packageFolders ]
				ifFalse: [ ^ StlError code: 'missing_argument' message: 'Give --package <Name> or --all.' exit: 2 ] ].
	reports := self verifyPackages: packages.
	missing := all ifTrue: [ self packagesMissingInFiles ] ifFalse: [ #() ].
	ok := (reports allSatisfy: [ :r | (r at: 'ok') == true ]) and: [ missing isEmpty ].
	result := OrderedDictionary new
		at: 'drift' put: ok not;
		at: 'packages' put: reports;
		yourself.
	all ifTrue: [ result at: 'packages_missing_in_files' put: missing asArray ].
	^ Array
		with: (OrderedDictionary new at: 'ok' put: ok; at: 'result' put: result; yourself)
		with: (ok ifTrue: [ 0 ] ifFalse: [ 1 ])
]

{ #category : 'commands' }
StlSave >> savePackage: aPackageOrNil all: all dryRun: dryRun verify: verify force: force [
	"Answer {response dictionary. exit code}."
	| resp changes byPkg warnings pkgs conflicts files marked result ok |
	(aPackageOrNil isNil and: [ all not ]) ifTrue: [
		^ StlError code: 'missing_argument' message: 'Give --package <Name> or --all. `stlive changes list` shows unsaved_by_package.' exit: 2 ].
	resp := cli
		call: 'changes.pending'
		args: ((aPackageOrNil notNil and: [ all not ])
			ifTrue: [ OrderedDictionary new at: 'package' put: aPackageOrNil; yourself ]
			ifFalse: [ OrderedDictionary new ])
		timeout: 30.
	(resp at: 'ok' ifAbsent: [ false ]) == true ifFalse: [ ^ Array with: resp with: 1 ].
	changes := ((resp at: 'result') at: 'changes' ifAbsent: [ #() ]) ifNil: [ #() ].
	byPkg := Dictionary new.
	warnings := OrderedCollection new.
	changes do: [ :c |
		(StlTonel string: c at: 'package')
			ifNil: [
				warnings add: (OrderedDictionary new
					at: 'change' put: (c at: 'index' ifAbsent: [ nil ]);
					at: 'class' put: (c at: 'class' ifAbsent: [ nil ]);
					at: 'selector' put: (c at: 'selector' ifAbsent: [ nil ]);
					at: 'problem' put: 'the change has no package (class created without one?), so it was NOT written; give the class a package and compile again';
					yourself) ]
			ifNotNil: [ :p | (byPkg at: p ifAbsentPut: [ OrderedCollection new ]) add: c ] ].
	pkgs := byPkg keys asArray sort: [ :a :b | StlTonel before: a than: b ].
	"first pass, nothing written: a conflict or an error in one package leaves all files as they are"
	conflicts := OrderedCollection new.
	pkgs do: [ :p | conflicts addAll: (self planChecked: (byPkg at: p) package: p dryRun: true) third ].
	(conflicts notEmpty and: [ force not ]) ifTrue: [
		^ Array
			with: (OrderedDictionary new
				at: 'ok' put: false;
				at: 'error' put: (OrderedDictionary new
					at: 'code' put: 'save_conflict';
					at: 'message' put: 'Nothing was written: ' , conflicts size printString , ' method(s) were changed both in the image and in the files since the image read them. Compare both versions (`stlive method show`, the file), then either load the files (they replace the image''s version) or run save --force (the image''s version replaces the file''s).';
					at: 'conflicts' put: conflicts asArray;
					at: 'dry_run' put: dryRun;
					yourself);
				yourself)
			with: 1 ].
	files := OrderedCollection new.
	marked := OrderedCollection new.
	pkgs do: [ :p |
		| plan |
		plan := self planChecked: (byPkg at: p) package: p dryRun: dryRun.
		files addAll: plan first.
		marked addAll: plan second ].
	"like Rust: a transport failure here ends the command (the files are written, the changes stay unsaved)"
	(dryRun not and: [ marked notEmpty ]) ifTrue: [
		cli call: 'changes.mark_saved' args: (OrderedDictionary new at: 'indexes' put: marked asArray; yourself) timeout: 30 ].
	result := OrderedDictionary new
		at: 'dry_run' put: dryRun;
		at: 'packages' put: pkgs;
		at: 'changes' put: marked size;
		at: 'files' put: files asArray;
		yourself.
	(marked isEmpty and: [ warnings isEmpty ]) ifTrue: [
		result at: 'note' put: 'No unsaved changes recorded. Use `stlive drift` to compare the image with the files.' ].
	conflicts ifNotEmpty: [ result at: 'conflicts_overwritten' put: conflicts asArray ].
	ok := warnings isEmpty.
	warnings ifNotEmpty: [ result at: 'warnings' put: warnings asArray ].
	(verify and: [ dryRun not ]) ifTrue: [
		| vp reports |
		vp := pkgs asOrderedCollection.
		(aPackageOrNil notNil and: [ all not ])
			ifTrue: [ (vp includes: aPackageOrNil) ifFalse: [ vp add: aPackageOrNil ] ]
			ifFalse: [ self packageFolders do: [ :p | (vp includes: p) ifFalse: [ vp add: p ] ] ].
		reports := self verifyPackages: vp.
		(reports anySatisfy: [ :r | (r at: 'ok') ~~ true ]) ifTrue: [ ok := false ].
		result at: 'verify' put: reports ].
	^ Array
		with: (OrderedDictionary new at: 'ok' put: ok; at: 'result' put: result; yourself)
		with: (ok ifTrue: [ 0 ] ifFalse: [ 1 ])
]

{ #category : 'commands' }
StlSave >> planChecked: changes package: aPackage dryRun: dryRun [
	^ [ self plan: changes package: aPackage dryRun: dryRun ]
		on: StlError
		do: [ :e |
			e code = 'save_failed'
				ifTrue: [ StlError code: 'save_failed' message: 'package ' , aPackage , ': ' , e messageText asString exit: 1 ]
				ifFalse: [ e pass ] ]
]
