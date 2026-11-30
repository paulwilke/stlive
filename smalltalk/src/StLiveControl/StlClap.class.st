"
Reads a command line the way clap read it for the Rust CLI (up to 0.10.0), from left to right, with the command
tree, options and positionals in StlHelp:

* global options (-i/--instance, --state-dir, --pretty, --log, --tag, --text) belong to the level where they stand
  (the top, a group such as `obj`, a command): twice at one level is a usage error, the deepest level wins;
* an option that takes a value takes the next word, unless that word looks like an option (then: usage error),
  except for options with allow_hyphen_values (start --vm-arg); `--x=v`, `-iV`, `-i=V` work as in clap;
* the value is checked like clap's value parser (PathBuf: not empty; u64/u32/u16/i32: number and range; String:
  UTF-8), and when clap checks it: an attached value (--x=v, -iV) at once, a separate one or a positional when the
  next option of its level is read (also -h/--help, --version) or when its level is done, which for a group is
  after the whole subcommand (so `--state-dir '' status --help` prints the help);
* unknown options, too many positionals and unknown subcommands are usage errors at the point where clap sees them;
* -h/--help asks for the help of the command level reached so far, --version/-V (top level only) for the version,
  `help [COMMAND]...` (at the top or in a group) for the help of that command; whatever follows is not looked at;
* `stlive` or a group without anything after it: the help, on stderr, exit 2.

The result: the globals (`globals`: long name -> value, true for flags), the command words (`path`, canonical: an
alias is replaced by its command's name) and the command's own words (`words`), where every option of the command is
one word '--name=value' or '--name', so StlArgs cannot mistake a value for an option; '--' and what follows are kept
as they are. Or a help request (`helpKey`, `helpToStderr`) or `version`.

A level may have hidden subcommands (`hidden` in its spec): read like the others, but not listed in the help
(clap's `hide = true`). `ctl` (the control image itself) is one.
"
Class {
	#name : 'StlClap',
	#superclass : 'Object',
	#instVars : [
		'commands',
		'words',
		'index',
		'node',
		'nodeKey',
		'seen',
		'tokensAtLevel',
		'positionals',
		'globals',
		'path',
		'leafWords',
		'helpKey',
		'helpToStderr',
		'version',
		'env',
		'levels',
		'invalidArgs',
		'invalidEnv',
		'wordIndex',
		'pending',
		'deferred'
	],
	#package : 'StLiveControl'
}

{ #category : 'instance creation' }
StlClap class >> parse: aCollection [
	^ self new parse: aCollection
]

{ #category : 'instance creation' }
StlClap class >> parse: aCollection env: aDictionary [
	^ self new parse: aCollection env: aDictionary
]

{ #category : 'accessing' }
StlClap >> globals [
	^ globals
]

{ #category : 'accessing' }
StlClap >> path [
	^ path asArray
]

{ #category : 'accessing' }
StlClap >> words [
	^ leafWords asArray
]

{ #category : 'accessing' }
StlClap >> helpKey [
	"nil, or the command path ('' for the top, 'obj show') whose help is asked for."
	^ helpKey
]

{ #category : 'accessing' }
StlClap >> helpToStderr [
	"clap's arg_required_else_help: `stlive` or `stlive obj` alone prints the help as an error (stderr, exit 2)."
	^ helpToStderr
]

{ #category : 'accessing' }
StlClap >> version [
	^ version
]

{ #category : 'parsing' }
StlClap >> parse: aCollection [
	^ self parse: aCollection env: Dictionary new
]

{ #category : 'parsing' }
StlClap >> parse: aCollection env: aDictionary [
	^ self parse: aCollection env: aDictionary invalidArgs: #() invalidEnv: Dictionary new
]

{ #category : 'parsing' }
StlClap >> parse: aCollection env: aDictionary invalidArgs: positions invalidEnv: names [
	"aDictionary: the caller's environment (clap `env =`: a variable that is set counts, even when empty).
	positions: the indexes of the words that are not UTF-8 (lossy in aCollection); names: a collection whose keys
	are the variables whose value is not UTF-8. clap rejects such a value only where it parses it as a String."
	env := aDictionary.
	invalidArgs := positions.
	invalidEnv := names.
	deferred := OrderedCollection new.
	levels := OrderedCollection new.
	words := aCollection asArray.
	commands := StlHelp data at: 'commands'.
	globals := Dictionary new.
	path := OrderedCollection new.
	leafWords := OrderedCollection new.
	helpToStderr := false.
	version := false.
	self enter: ''.
	index := 1.
	[ index <= words size and: [ helpKey isNil and: [ version not ] ] ] whileTrue: [ self step ].
	(helpKey isNil and: [ version not ]) ifTrue: [ self finish ]
]

{ #category : 'parsing' }
StlClap >> enter: aKey [
	"A new command level: its own record of the arguments seen (clap checks repeats per level)."
	"the values still pending at the level left are parsed when that level is done: after the new one"
	pending ifNotNil: [ deferred addAll: pending ].
	pending := OrderedCollection new.
	nodeKey := aKey.
	node := commands at: aKey.
	seen := Set new.
	levels add: seen.
	tokensAtLevel := 0.
	positionals := 0
]

{ #category : 'parsing' }
StlClap >> step [
	| w |
	w := words at: index.
	wordIndex := index.
	index := index + 1.
	tokensAtLevel := tokensAtLevel + 1.
	w = '--' ifTrue: [ ^ self dashes ].
	(w beginsWith: '--') ifTrue: [ ^ self long: w ].
	((w beginsWith: '-') and: [ w size > 1 ]) ifTrue: [ ^ self shorts: w ].
	^ self word: w
]

{ #category : 'parsing' }
StlClap >> finish [
	"The words are used up without a help request: a group still needs its subcommand. Then clap takes the values
	of `env =` variables for the options not given, through the same value parser; the values still pending at
	this level and at the levels above it are parsed (each level after its subcommand)."
	self isGroup ifFalse: [
		self resolvePending.
		self checkEnv.
		^ deferred do: [ :e | self checkPending: e ] ].
	(tokensAtLevel = 0 and: [ self globalEnvGiven not ]) ifTrue: [
		helpKey := nodeKey.
		^ helpToStderr := true ].
	StlError usage: '''' , (' ' join: (#( 'stlive' ) , path asArray)) , ''' requires a subcommand but one was not provided'
]

{ #category : 'parsing' }
StlClap >> dashes [
	"'--': the rest are positionals of the command (clap's escape); a group takes none."
	| rest allowed |
	rest := words allButFirst: index - 1.
	index := words size + 1.
	self isGroup ifTrue: [
		"a '--' alone is no argument for arg_required_else_help: `stlive --` prints the help (stderr, exit 2)"
		rest ifEmpty: [
			tokensAtLevel := tokensAtLevel - 1.
			^ self finish ].
		StlError usage: 'unexpected argument ''' , rest first , ''' found' ].
	allowed := (self maxPositionals: true) - positionals max: 0.
	rest size > allowed ifTrue: [ StlError usage: 'unexpected argument ''' , (rest at: allowed + 1) , ''' found' ].
	rest doWithIndex: [ :w :k |
		pending add: { w. self positionalType: positionals + k. words size - rest size + k } ].
	leafWords add: '--'; addAll: rest
]

{ #category : 'parsing' }
StlClap >> long: aWord [
	| eq name attached opt |
	eq := aWord indexOf: $=.
	name := eq = 0 ifTrue: [ aWord allButFirst: 2 ] ifFalse: [ aWord copyFrom: 3 to: eq - 1 ].
	attached := eq = 0 ifTrue: [ nil ] ifFalse: [ aWord allButFirst: eq ].
	opt := (node at: 'options') detect: [ :o | (o at: 'long') = name ] ifNone: [
		StlError usage: 'unexpected argument ''--' , name , ''' found' ].
	self take: opt attached: attached
]

{ #category : 'parsing' }
StlClap >> shorts: aWord [
	"A cluster of short options: -h, -V, -iNAME, -i=NAME, -i NAME (clap: a flag acts at once; an option with a value
	takes the rest of the word, or the next word)."
	| i opt rest |
	i := 2.
	[ i <= aWord size ] whileTrue: [
		opt := (node at: 'options') detect: [ :o | (o at: 'short') = (aWord at: i) asString ] ifNone: [
			StlError usage: 'unexpected argument ''-' , (aWord at: i) asString , ''' found' ].
		(opt at: 'action') = 'value' ifTrue: [
			rest := aWord allButFirst: i.
			(rest beginsWith: '=') ifTrue: [ rest := rest allButFirst ].
			^ self take: opt attached: (i = aWord size ifTrue: [ nil ] ifFalse: [ rest ]) ].
		self take: opt attached: nil.
		(helpKey notNil or: [ version ]) ifTrue: [ ^ self ].
		i := i + 1 ]
]

{ #category : 'parsing' }
StlClap >> take: opt attached: aValueOrNil [
	| action value |
	action := opt at: 'action'.
	action = 'value' ifFalse: [
		aValueOrNil ifNotNil: [
			StlError usage: 'unexpected value ''' , aValueOrNil , ''' for ''' , (self display: opt) , ''' found; no more were expected' ] ].
	"clap's react: the values still pending at this level are parsed first"
	self resolvePending.
	action = 'help' ifTrue: [ ^ helpKey := nodeKey ].
	action = 'version' ifTrue: [ ^ version := true ].
	action = 'flag'
		ifTrue: [ value := true ]
		ifFalse: [
			value := aValueOrNil
				ifNil: [ self nextValueFor: opt ]
				ifNotNil: [ self checkPending: { aValueOrNil. opt. wordIndex } ] ].
	self occurrence: opt.
	(opt at: 'global')
		ifTrue: [ globals at: (opt at: 'long') put: value ]
		ifFalse: [
			leafWords add: (action = 'flag'
				ifTrue: [ '--' , (opt at: 'long') ]
				ifFalse: [ '--' , (opt at: 'long') , '=' , value ]) ]
]

{ #category : 'parsing' }
StlClap >> nextValueFor: opt [
	"The separate value of an option. A word that looks like an option is none (clap: a new argument), unless the
	option allows hyphen values; '-' alone is a value."
	| v |
	index > words size ifTrue: [ self missingValue: opt ].
	v := words at: index.
	((opt at: 'hyphen') not and: [ v size > 1 and: [ v first = $- ] ]) ifTrue: [ self missingValue: opt ].
	"parsed later (clap's pending values)"
	pending add: { v. opt. index }.
	index := index + 1.
	tokensAtLevel := tokensAtLevel + 1.
	^ v
]

{ #category : 'parsing' }
StlClap >> missingValue: opt [
	StlError usage: 'a value is required for ''' , (self display: opt) , ''' but none was supplied'
]

{ #category : 'parsing' }
StlClap >> occurrence: opt [
	"clap: an argument that is not repeatable may be given once per command level."
	(opt at: 'multiple' ifAbsent: [ false ]) ifTrue: [ ^ self ].
	(seen includes: (opt at: 'long')) ifTrue: [
		StlError usage: 'the argument ''' , (self display: opt) , ''' cannot be used multiple times' ].
	seen add: (opt at: 'long')
]

{ #category : 'parsing' }
StlClap >> resolvePending [
	| list |
	pending isEmpty ifTrue: [ ^ self ].
	list := pending.
	pending := OrderedCollection new.
	list do: [ :e | self checkPending: e ]
]

{ #category : 'parsing' }
StlClap >> checkPending: anEntry [
	"anEntry: { value. option spec, or 'path'/'string' for a positional. index of its word }. A word that is not
	UTF-8 is a PathBuf's bytes, or clap's usage error for a String. Answers the value."
	| value spec type |
	value := anEntry first.
	spec := anEntry second.
	type := spec isString ifTrue: [ spec ] ifFalse: [ spec at: 'type' ].
	((invalidArgs includes: anEntry third) and: [ type ~= 'path' ]) ifTrue: [ self invalidUtf8 ].
	spec isString ifTrue: [
		(type = 'path' and: [ value isEmpty ]) ifTrue: [ StlError usage: 'a value is required but none was supplied' ].
		^ value ].
	^ self checked: value for: spec
]

{ #category : 'parsing' }
StlClap >> invalidUtf8 [
	StlError usage: 'invalid UTF-8 was detected in one or more arguments'
]

{ #category : 'parsing' }
StlClap >> checked: aString for: opt [
	"clap's value parsers: PathBuf refuses an empty value; u64 is u64::from_str; u32, u16, i32 go through i64 and a
	range check."
	| type n range |
	type := opt at: 'type'.
	type = 'string' ifTrue: [ ^ aString ].
	type = 'path' ifTrue: [
		aString isEmpty ifTrue: [ self missingValue: opt ].
		^ aString ].
	type = 'u64' ifTrue: [ StlArgs parseInteger: aString for: (self display: opt). ^ aString ].
	n := self class parseI64: aString for: (self display: opt).
	range := Dictionary new
		at: 'u32' put: 0 -> 4294967295;
		at: 'u16' put: 0 -> 65535;
		at: 'i32' put: -2147483648 -> 2147483647;
		yourself.
	range := range at: type.
	(n between: range key and: range value) ifFalse: [
		StlError usage: 'invalid value ''' , aString , ''' for ''' , (self display: opt) , ''': ' , n printString , ' is not in '
			, range key printString , '..=' , range value printString ].
	^ aString
]

{ #category : 'parsing' }
StlClap class >> parseI64: aString for: aName [
	"Rust's i64::from_str: an optional sign, then digits."
	| digits n |
	aString isEmpty ifTrue: [ StlError usage: 'invalid value '''' for ''' , aName , ''': cannot parse integer from empty string' ].
	digits := ('+-' includes: aString first) ifTrue: [ aString allButFirst ] ifFalse: [ aString ].
	(digits notEmpty and: [ digits allSatisfy: [ :c | c between: $0 and: $9 ] ])
		ifFalse: [ StlError usage: 'invalid value ''' , aString , ''' for ''' , aName , ''': invalid digit found in string' ].
	n := digits asInteger.
	aString first = $- ifTrue: [ n := n negated ].
	(n between: -9223372036854775808 and: 9223372036854775807) ifFalse: [
		StlError usage: 'invalid value ''' , aString , ''' for ''' , aName , ''': number too large to fit in target type' ].
	^ n
]

{ #category : 'parsing' }
StlClap >> word: aWord [
	"A subcommand (in a group) or a positional (in a command)."
	| name |
	self isGroup ifFalse: [ ^ self positional: aWord ].
	name := self subcommandNamed: aWord.
	name = 'help' ifTrue: [ ^ self helpCommand ].
	name ifNil: [ StlError usage: 'unrecognized subcommand ''' , aWord , '''' ].
	path add: name.
	self enter: (' ' join: path)
]

{ #category : 'parsing' }
StlClap >> positional: aWord [
	positionals := positionals + 1.
	positionals > (self maxPositionals: false) ifTrue: [ StlError usage: 'unexpected argument ''' , aWord , ''' found' ].
	pending add: { aWord. self positionalType: positionals. wordIndex }.
	leafWords add: aWord
]

{ #category : 'parsing' }
StlClap >> helpCommand [
	"clap's `help [COMMAND]...`: every word names a subcommand of the one before."
	| key |
	key := nodeKey.
	[ index <= words size ] whileTrue: [
		| w sub n |
		w := words at: index.
		index := index + 1.
		n := commands at: key.
		sub := ((n at: 'subcommands') isEmpty or: [ n at: 'help_command' ifAbsent: [ false ] ])
			ifTrue: [ nil ]
			ifFalse: [ self subcommandNamed: w in: key ].
		sub ifNil: [ StlError usage: 'unrecognized subcommand ''' , w , '''' ].
		key := key isEmpty ifTrue: [ sub ] ifFalse: [ key , ' ' , sub ] ].
	key = nodeKey ifFalse: [ ^ helpKey := key ].
	"`help` alone: the help of the level it stands on"
	helpKey := nodeKey
]

{ #category : 'spec' }
StlClap >> isGroup [
	^ (node at: 'subcommands') notEmpty
]

{ #category : 'spec' }
StlClap >> maxPositionals: withLast [
	"How many positionals the command takes (before '--': without clap's `last` one)."
	| n |
	n := 0.
	(node at: 'positionals') do: [ :p |
		(withLast or: [ (p at: 'last') not ]) ifTrue: [
			(p at: 'multiple') ifTrue: [ ^ SmallInteger maxVal ].
			n := n + 1 ] ].
	^ n
]

{ #category : 'spec' }
StlClap >> positionalType: n [
	"'path' for the n-th positional when it is a PathBuf in the Rust CLI, else 'string' (a repeatable last one takes
	the rest)."
	| ps p |
	ps := node at: 'positionals'.
	ps isEmpty ifTrue: [ ^ 'string' ].
	p := ps at: (n min: ps size).
	^ (self class pathPositionals includes: nodeKey , ' ' , (p at: 'name')) ifTrue: [ 'path' ] ifFalse: [ 'string' ]
]

{ #category : 'spec' }
StlClap class >> pathPositionals [
	"main.rs: the positionals of type PathBuf (the generated spec has no types for positionals)."
	^ #( 'image export OUT' )
]

{ #category : 'spec' }
StlClap >> subcommandNamed: aWord [
	^ self subcommandNamed: aWord in: nodeKey
]

{ #category : 'spec' }
StlClap >> subcommandNamed: aWord in: aKey [
	"The subcommand's name, also for an alias (clap `alias`, e.g. list for instances; the port's StlCommand paths
	know them), or nil."
	| prefix |
	(((commands at: aKey) at: 'subcommands') includes: aWord) ifTrue: [ ^ aWord ].
	(((commands at: aKey) at: 'hidden' ifAbsent: [ #() ]) includes: aWord) ifTrue: [ ^ aWord ].
	prefix := aKey isEmpty ifTrue: [ '' ] ifFalse: [ aKey , ' ' ].
	StlCommand allSubclasses do: [ :cls |
		((cls paths includes: prefix , aWord) and: [ cls paths first ~= (prefix , aWord) and: [ commands includesKey: cls paths first ] ])
			ifTrue: [ ^ (cls paths first substrings: ' ') last ] ].
	^ nil
]

{ #category : 'spec' }
StlClap >> display: opt [
	"How clap names an argument in its errors: '--log <LOG>', '--pretty'."
	^ (opt at: 'value') ifNil: [ '--' , (opt at: 'long') ] ifNotNil: [ :v | '--' , (opt at: 'long') , ' <' , v , '>' ]
]

{ #category : 'help' }
StlClap class >> helpText: aKey env: aDictionary [
	"clap's help of a command path, as the Rust binary prints it. It shows the caller's value of each `env =`
	variable ([env: STLIVE_LOG=/tmp/x]); the texts are generated with those variables unset."
	| text out start i close name |
	text := (StlHelp data at: 'texts') at: aKey.
	out := WriteStream on: (String new: text size).
	start := 1.
	[ i := text indexOfSubCollection: '[env: ' startingAt: start.
	i > 0 ] whileTrue: [
		close := text indexOfSubCollection: '=]' startingAt: i.
		name := text copyFrom: i + 6 to: close - 1.
		out nextPutAll: (text copyFrom: start to: close); nextPutAll: (aDictionary at: name ifAbsent: [ '' ]).
		start := close + 1 ].
	out nextPutAll: (text copyFrom: start to: text size).
	^ out contents
]

{ #category : 'help' }
StlClap class >> versionLine [
	"clap's --version: 'stlive 0.11.0' and LF."
	^ StlHelp data at: 'version'
]

{ #category : 'environment' }
StlClap >> globalEnvGiven [
	"A global option set by its environment variable counts as an argument: then `stlive obj` alone is an error, not
	the help."
	^ ((commands at: '') at: 'options') anySatisfy: [ :o |
		(o at: 'env' ifAbsent: [ nil ]) notNil and: [ env includesKey: (o at: 'env') ] ]
]

{ #category : 'environment' }
StlClap >> checkEnv [
	"clap parses the value of an `env =` variable (also an empty one) when the option is missing: a global one when a
	command level lacks it, the command's own one when the command lacks it. An empty PathBuf or a bad number is a
	usage error."
	(node at: 'options') do: [ :o |
		| name |
		name := o at: 'env' ifAbsent: [ nil ].
		(name notNil and: [ env includesKey: name ]) ifTrue: [
			((o at: 'global')
				ifTrue: [ levels anySatisfy: [ :level | (level includes: (o at: 'long')) not ] ]
				ifFalse: [ (seen includes: (o at: 'long')) not ])
					ifTrue: [
						((invalidEnv includesKey: name) and: [ (o at: 'type') ~= 'path' ]) ifTrue: [ self invalidUtf8 ].
						self checked: (env at: name) for: o ] ] ]
]
