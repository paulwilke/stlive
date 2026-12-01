Extension { #name : 'String' }

{ #category : '*StLiveControl' }
String >> stlIsWhitespaceAt: anIndex [
	"Unicode White_Space, as Rust's char::is_whitespace (Pharo's isSeparator knows only ASCII)."
	| v |
	v := (self at: anIndex) asInteger.
	^ (v between: 9 and: 13) or: [ v = 32 or: [ v = 16r85 or: [ v = 16rA0 or: [ v = 16r1680
		or: [ (v between: 16r2000 and: 16r200A) or: [ v = 16r2028 or: [ v = 16r2029 or: [ v = 16r202F
		or: [ v = 16r205F or: [ v = 16r3000 ] ] ] ] ] ] ] ] ] ]
]

{ #category : '*StLiveControl' }
String >> stlTrimLeft [
	"Rust trim_start."
	| a |
	a := 1.
	[ a <= self size and: [ self stlIsWhitespaceAt: a ] ] whileTrue: [ a := a + 1 ].
	^ self allButFirst: a - 1
]

{ #category : '*StLiveControl' }
String >> stlTrimRight [
	"Rust trim_end."
	| z |
	z := self size.
	[ z > 0 and: [ self stlIsWhitespaceAt: z ] ] whileTrue: [ z := z - 1 ].
	^ self first: z
]

{ #category : '*StLiveControl' }
String >> stlTrim [
	"Rust trim."
	^ self stlTrimLeft stlTrimRight
]

{ #category : '*StLiveControl' }
String >> stlWords [
	"Rust split_whitespace."
	| words start i |
	words := OrderedCollection new.
	i := 1.
	[ i <= self size ] whileTrue: [
		[ i <= self size and: [ self stlIsWhitespaceAt: i ] ] whileTrue: [ i := i + 1 ].
		start := i.
		[ i <= self size and: [ (self stlIsWhitespaceAt: i) not ] ] whileTrue: [ i := i + 1 ].
		i > start ifTrue: [ words add: (self copyFrom: start to: i - 1) ] ].
	^ words asArray
]
