"
A work image as the stlive CLI knows it (Rust: `Instance`): an instance name in a state directory, with the files
<name>.port.json, <name>.pid, <name>.config.json, <name>.log, <name>.image ...

stateDir is kept as the user gave it (it appears in messages as Rust shows it); file access goes through `dir`, the
same path made absolute against the launcher's working directory.
"
Class {
	#name : 'StlTarget',
	#superclass : 'Object',
	#instVars : [
		'name',
		'stateDir',
		'cwd',
		'home'
	],
	#package : 'StLiveControl'
}

{ #category : 'instance creation' }
StlTarget class >> name: aName stateDir: aPath [
	^ self new setName: aName stateDir: aPath cwd: nil home: nil
]

{ #category : 'instance creation' }
StlTarget class >> name: aName stateDir: aPath cwd: aCwd home: aHome [
	"aHome (an StlHome) supplies the hint where else an instance of this name runs; it may be nil."
	^ self new setName: aName stateDir: aPath cwd: aCwd home: aHome
]

{ #category : 'initialization' }
StlTarget >> setName: aName stateDir: aPath cwd: aCwd home: aHome [
	name := aName.
	stateDir := aPath.
	cwd := aCwd.
	home := aHome
]

{ #category : 'accessing' }
StlTarget >> name [
	^ name
]

{ #category : 'accessing' }
StlTarget >> stateDir [
	"As given (for messages)."
	^ stateDir
]

{ #category : 'accessing' }
StlTarget >> dir [
	"The state directory as an absolute FileReference."
	^ ((stateDir beginsWith: '/') or: [ cwd isNil ])
		ifTrue: [ stateDir asFileReference ]
		ifFalse: [ cwd asFileReference resolveString: stateDir ]
]

{ #category : 'accessing' }
StlTarget >> withName: otherName [
	"The instance otherName in the same state directory."
	^ self class name: otherName stateDir: stateDir cwd: cwd home: home
]

{ #category : 'files' }
StlTarget >> path: anExtension [
	"<dir>/<name>.<ext> (Rust: Instance::path)."
	^ self dir / (name , '.' , anExtension)
]

{ #category : 'files' }
StlTarget >> pathString: anExtension [
	"The path as Rust displays it: the state directory as given, joined with the file name."
	^ (stateDir endsWith: '/')
		ifTrue: [ stateDir , name , '.' , anExtension ]
		ifFalse: [ stateDir , '/' , name , '.' , anExtension ]
]

{ #category : 'accessing' }
StlTarget >> portFile [
	^ self path: 'port.json'
]

{ #category : 'state' }
StlTarget >> portInfo [
	"The parsed port file, or nil when it is missing, not UTF-8 or not JSON (Rust: port_info, read_to_string and
	serde_json::from_str: any JSON value, nothing after it)."
	| file |
	file := self portFile.
	"read_to_string fails on a directory (reading one never ends in Pharo): only a file is read"
	file isFile ifFalse: [ ^ nil ].
	"A file that holds JSON null is there for Rust (Some(Null)): it is answered as #null, which has no port."
	^ [ (StlJson readStrict: (StlUtf8 decode: (file binaryReadStreamDo: [ :in | in upToEnd ]))) ifNil: [ #null ] ]
		on: Error
		do: [ :e | nil ]
]

{ #category : 'state' }
StlTarget >> pid [
	"Rust: read_to_string, trim, parse::<i32> (an optional sign, ASCII digits, within i32)."
	| file text digits value |
	file := self path: 'pid'.
	file isFile ifFalse: [ ^ nil ].
	text := [ (StlUtf8 decode: (file binaryReadStreamDo: [ :in | in upToEnd ])) stlTrim ] on: Error do: [ :e | ^ nil ].
	digits := (text notEmpty and: [ '+-' includes: text first ]) ifTrue: [ text allButFirst ] ifFalse: [ text ].
	(digits notEmpty and: [ digits allSatisfy: [ :c | c between: $0 and: $9 ] ]) ifFalse: [ ^ nil ].
	value := digits asNumber.
	(text first = $-) ifTrue: [ value := value negated ].
	^ (value between: -2147483648 and: 2147483647) ifTrue: [ value ] ifFalse: [ nil ]
]

{ #category : 'state' }
StlTarget >> alive [
	^ self pid ifNil: [ false ] ifNotNil: [ :p | StlPosix pidAlive: p ]
]

{ #category : 'state' }
StlTarget >> aliveWithPort [
	^ self alive and: [ self portInfo notNil ]
]

{ #category : 'config' }
StlTarget >> config [
	"<name>.config.json as an ordered dictionary (empty when missing or unreadable)."
	| file |
	file := self path: 'config.json'.
	file isFile ifFalse: [ ^ OrderedDictionary new ].
	^ ([ StlJson readStrict: (StlUtf8 decode: (file binaryReadStreamDo: [ :in | in upToEnd ])) ] on: Error do: [ :e | nil ])
		ifNil: [ OrderedDictionary new ]
		ifNotNil: [ :d | d isDictionary ifTrue: [ d ] ifFalse: [ OrderedDictionary new ] ]
]

{ #category : 'config' }
StlTarget >> writeConfig: aDictionary [
	StlFiles writeText: (StlJson string: aDictionary) to: (self path: 'config.json')
]

{ #category : 'config' }
StlTarget >> mark: aKey value: aValue [
	"Set one key in the config (Rust testrun::mark)."
	| cfg |
	cfg := self config.
	cfg at: aKey put: aValue.
	self writeConfig: cfg
]

{ #category : 'config' }
StlTarget >> isTemporary [
	"Started by `test run --fresh`."
	^ (self config at: 'temporary' ifAbsent: [ nil ]) == true
]

{ #category : 'files' }
StlTarget >> removeFiles [
	"Delete <name>.* in the state directory (a stopped temporary instance; testrun::remove_files). The shared
	sources file stays."
	| prefix |
	prefix := name , '.'.
	self dir exists ifFalse: [ ^ self ].
	"remove_file on every entry (unlink: a symlink goes, also one to a directory; a directory stays)"
	self dir children do: [ :f |
		(f basename beginsWith: prefix) ifTrue: [ StlPosix unlink: f fullName ] ]
]

{ #category : 'connecting' }
StlTarget >> info [
	"The port file's content, any JSON value (Rust try_call takes the port with `rustPort:`); not_running (exit 3)
	when there is none."
	| info |
	info := self portInfo.
	info ifNil: [
		^ StlError
			code: 'not_running'
			message: 'Instance ''' , name , ''' is not running (no port file in ' , stateDir , '). Start it with: stlive start' , self elsewhereHint
			exit: 3 ].
	^ info
]

{ #category : 'connecting' }
StlTarget class >> rustPort: info [
	"main::try_call: info[port].as_u64().unwrap_or(0) as u16. Missing, negative or not an integer: 0;
	larger than 65535: cut to 16 bits."
	| p |
	p := info isDictionary ifTrue: [ info at: 'port' ifAbsent: [ nil ] ] ifFalse: [ nil ].
	(p isInteger and: [ p between: 0 and: 18446744073709551615 ]) ifFalse: [ ^ 0 ].
	^ p bitAnd: 16rFFFF
]

{ #category : 'connecting' }
StlTarget >> elsewhereHint [
	"Rust elsewhere_hint: where an instance of this name does run, and which instances run here."
	| found here hint |
	home ifNil: [ ^ '' ].
	found := (home otherStateDirsThan: self dir fullName cwd: cwd)
		select: [ :d | ((StlTarget name: name stateDir: d) aliveWithPort) ].
	here := self dir exists
		ifTrue: [ (self dir files
			select: [ :f | f basename endsWith: '.port.json' ]
			thenCollect: [ :f | f basename allButLast: '.port.json' size ]) asOrderedCollection ]
		ifFalse: [ OrderedCollection new ].
	here := (here select: [ :n | (self withName: n) aliveWithPort ]) asSortedCollection: [ :a :b | StlTonel before: a than: b ].
	hint := String new writeStream.
	found ifNotEmpty: [
		hint nextPutAll: '. An instance ''' , name , ''' is running in another state directory: ' , (', ' join: found) , ' (use --state-dir or STLIVE_DIR to reach it)' ].
	here ifNotEmpty: [
		hint nextPutAll: '. Running here: ' , (', ' join: here asArray) , ' (choose one with -i)' ].
	^ hint contents
]
