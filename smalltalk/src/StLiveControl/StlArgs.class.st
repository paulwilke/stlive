"
The words of one command after its name, read the way clap reads the Rust CLI's: options may stand anywhere,
'--name=value' equals '--name value', '--' ends the options (what follows is positional even when it starts with '-').

Typical use in a command:
	limit := args integer: '--limit'.
	full := args flag: '--full'.
	ref := args required: 'REF'.
	args done.
`done` rejects whatever is left: an unknown option or a surplus positional (usage error, exit 2).
"
Class {
	#name : 'StlArgs',
	#superclass : 'Object',
	#instVars : [
		'words',
		'positionals',
		'afterDashes',
		'lastTaken'
	],
	#package : 'StLiveControl'
}

{ #category : 'instance creation' }
StlArgs class >> on: aCollection [
	^ self new setWords: aCollection
]

{ #category : 'initialization' }
StlArgs >> setWords: aCollection [
	| end |
	words := aCollection asOrderedCollection copy.
	end := words indexOf: '--'.
	afterDashes := end = 0
		ifTrue: [ OrderedCollection new ]
		ifFalse: [
			| tail |
			tail := (words copyFrom: end + 1 to: words size) asOrderedCollection.
			words := (words copyFrom: 1 to: end - 1) asOrderedCollection.
			tail ].
	positionals := nil
]

{ #category : 'options' }
StlArgs >> option: aName [
	"The value of '--name VALUE' or '--name=VALUE' (removed from the words), or nil. As with clap: given twice is a
	usage error, and a separate VALUE may not look like an option ('-' alone is a value)."
	| value |
	value := nil.
	[ (self takeOption: aName hyphenValues: false) notNil ] whileTrue: [
		value ifNotNil: [ StlError usage: 'the argument ''' , aName , ''' cannot be used multiple times' ].
		value := lastTaken ].
	^ value
]

{ #category : 'options' }
StlArgs >> path: aName [
	"An option with a path value (clap PathBuf): like option:, but an empty value counts as missing."
	^ (self option: aName) ifNotNil: [ :v |
		v isEmpty ifTrue: [ StlError usage: 'a value is required for ''' , aName , ''' but none was supplied' ].
		v ]
]

{ #category : 'options' }
StlArgs >> multiple: aName [
	"Every value of a repeatable option (clap Vec), in order. Unlike options:, a separate value may not look like an
	option (clap without allow_hyphen_values)."
	| values |
	values := OrderedCollection new.
	[ (self takeOption: aName hyphenValues: false) notNil ] whileTrue: [ values add: lastTaken ].
	^ values asArray
]

{ #category : 'options' }
StlArgs >> paths: aName [
	"Every value of a repeatable path option (clap Vec<PathBuf>), in order: like multiple:, and an empty value counts
	as missing."
	^ (self multiple: aName) collect: [ :v |
		v isEmpty ifTrue: [ StlError usage: 'a value is required for ''' , aName , ''' but none was supplied' ].
		v ]
]

{ #category : 'options' }
StlArgs >> options: aName [
	"Every value of a repeatable option, in order."
	| values |
	values := OrderedCollection new.
	[ (self takeOption: aName) notNil ] whileTrue: [ values add: lastTaken ].
	^ values asArray
]

{ #category : 'options' }
StlArgs >> takeOption: aName [
	"Remove the first occurrence of the option; answer true (its value is in lastTaken) or nil."
	^ self takeOption: aName hyphenValues: true
]

{ #category : 'options' }
StlArgs >> takeOption: aName hyphenValues: allowHyphen [
	"Remove the first occurrence of the option; answer true (its value is in lastTaken) or nil. Without allowHyphen a
	separate value that starts with '-' (other than '-' alone) is an unexpected argument, as clap sees it."
	| prefix i |
	prefix := aName , '='.
	i := words findFirst: [ :each | each = aName or: [ each beginsWith: prefix ] ].
	i = 0 ifTrue: [ ^ nil ].
	(words at: i) = aName
		ifTrue: [
			i = words size ifTrue: [ StlError usage: 'a value is required for ''' , aName , ''' but none was supplied' ].
			lastTaken := words at: i + 1.
			(allowHyphen not and: [ lastTaken size > 1 and: [ lastTaken first = $- ] ]) ifTrue: [
				StlError usage: 'unexpected argument ''' , lastTaken , ''' found' ].
			words removeAt: i + 1; removeAt: i ]
		ifFalse: [
			lastTaken := (words at: i) allButFirst: prefix size.
			words removeAt: i ].
	^ true
]

{ #category : 'options' }
StlArgs >> occurrences: aName [
	"How often an option or flag is given (before '--'), counting '--name=value' too; for clap's refusal of a
	non-repeatable argument given twice. Takes nothing."
	| prefix |
	prefix := aName , '='.
	^ words count: [ :each | each = aName or: [ each beginsWith: prefix ] ]
]

{ #category : 'options' }
StlArgs >> integer: aName [
	"An option with a non-negative integer value, or nil."
	^ (self option: aName) ifNotNil: [ :v | self class parseInteger: v for: aName ]
]

{ #category : 'options' }
StlArgs >> flag: aName [
	"true when the flag is given; given twice is a usage error, as with clap."
	| found i |
	found := false.
	[ (i := words indexOf: aName) > 0 ] whileTrue: [
		found ifTrue: [ StlError usage: 'the argument ''' , aName , ''' cannot be used multiple times' ].
		found := true.
		words removeAt: i ].
	^ found
]

{ #category : 'positionals' }
StlArgs >> positionalList [
	"The positional words, once all options of the command have been taken. Anything left that looks like an option
	is unknown (clap: unexpected argument)."
	positionals ifNil: [
		words do: [ :each |
			((each beginsWith: '-') and: [ each ~= '-' ]) ifTrue: [
				StlError usage: 'unexpected argument ''' , each , ''' found' ] ].
		positionals := words , afterDashes.
		words := OrderedCollection new.
		afterDashes := OrderedCollection new ].
	^ positionals
]

{ #category : 'positionals' }
StlArgs >> next [
	"The next positional, or nil."
	^ self positionalList ifEmpty: [ nil ] ifNotEmpty: [ :p | p removeFirst ]
]

{ #category : 'positionals' }
StlArgs >> required: aLabel [
	^ self next ifNil: [ StlError usage: 'the following required argument was not provided: <' , aLabel , '>' ]
]

{ #category : 'positionals' }
StlArgs >> nextInteger: aLabel [
	"An optional positional integer, or nil."
	^ self next ifNotNil: [ :v | self class parseInteger: v for: aLabel ]
]

{ #category : 'positionals' }
StlArgs >> rest [
	"All remaining positionals."
	| all |
	all := self positionalList copy.
	positionals removeAll.
	^ all asArray
]

{ #category : 'checking' }
StlArgs >> done [
	"Nothing may be left: an unknown option or an extra positional is a usage error."
	self positionalList ifNotEmpty: [ :p | StlError usage: 'unexpected argument ''' , p first , ''' found' ]
]

{ #category : 'parsing' }
StlArgs class >> parseInteger: aString for: aName [
	"Rust's u64::from_str: an optional '+', then digits, at most 2^64 - 1."
	| digits n |
	aString isEmpty ifTrue: [ StlError usage: 'invalid value '''' for ''' , aName , ''': cannot parse integer from empty string' ].
	digits := (aString first = $+) ifTrue: [ aString allButFirst ] ifFalse: [ aString ].
	(digits notEmpty and: [ digits allSatisfy: [ :c | c between: $0 and: $9 ] ])
		ifFalse: [ StlError usage: 'invalid value ''' , aString , ''' for ''' , aName , ''': invalid digit found in string' ].
	n := digits asInteger.
	n > 18446744073709551615 ifTrue: [
		StlError usage: 'invalid value ''' , aString , ''' for ''' , aName , ''': number too large to fit in target type' ].
	^ n
]

{ #category : 'positionals' }
StlArgs >> rawWords [
	"Everything not taken yet, unparsed (with the '--' marker): run takes its script arguments this way."
	| all |
	all := words copy.
	afterDashes ifNotEmpty: [ all add: '--'; addAll: afterDashes ].
	words := OrderedCollection new.
	afterDashes := OrderedCollection new.
	^ all
]
