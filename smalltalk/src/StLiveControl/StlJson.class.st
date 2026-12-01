"
Compact JSON exactly as the Rust client's serde_json writes it (key order kept, '/' not escaped, non-ASCII raw,
control characters as \n \t \r \b \f or \u00XX), so outputs of both clients can be compared byte for byte.
Reading (readStrict:, StlJsonParser) parses as serde_json does, into ordered maps: only plain data, never arbitrary
classes, and no NeoJSON (the control image is built from a plain Pharo image).
"
Class {
	#name : 'StlJson',
	#superclass : 'Object',
	#package : 'StLiveControl'
}

{ #category : 'reading' }
StlJson class >> read: aStringOrBytes [
	"The package's own parser (readStrict:): the control image needs nothing beyond a plain Pharo image."
	^ self readStrict: aStringOrBytes
]

{ #category : 'writing' }
StlJson class >> bytes: anObject [
	^ (self string: anObject) utf8Encoded
]

{ #category : 'writing' }
StlJson class >> string: anObject [
	^ String streamContents: [ :s | self write: anObject on: s ]
]

{ #category : 'writing' }
StlJson class >> write: anObject on: aStream [
	anObject isNil ifTrue: [ ^ aStream nextPutAll: 'null' ].
	anObject == true ifTrue: [ ^ aStream nextPutAll: 'true' ].
	anObject == false ifTrue: [ ^ aStream nextPutAll: 'false' ].
	anObject isString ifTrue: [ ^ self writeString: anObject on: aStream ].
	anObject isInteger ifTrue: [ ^ aStream print: anObject ].
	anObject isNumber ifTrue: [ ^ self writeFloat: anObject asFloat on: aStream ].
	anObject isDictionary ifTrue: [
		aStream nextPut: ${.
		anObject associations
			do: [ :a | self writeString: a key asString on: aStream. aStream nextPut: $:. self write: a value on: aStream ]
			separatedBy: [ aStream nextPut: $, ].
		^ aStream nextPut: $} ].
	anObject isCollection ifTrue: [
		aStream nextPut: $[.
		anObject do: [ :e | self write: e on: aStream ] separatedBy: [ aStream nextPut: $, ].
		^ aStream nextPut: $] ].
	^ self writeString: anObject printString on: aStream
]

{ #category : 'writing' }
StlJson class >> writeString: aString on: aStream [
	aStream nextPut: $".
	aString do: [ :c |
		| v |
		v := c asInteger.
		c = $" ifTrue: [ aStream nextPutAll: '\"' ] ifFalse: [
		c = $\ ifTrue: [ aStream nextPutAll: '\\' ] ifFalse: [
		v = 10 ifTrue: [ aStream nextPutAll: '\n' ] ifFalse: [
		v = 13 ifTrue: [ aStream nextPutAll: '\r' ] ifFalse: [
		v = 9 ifTrue: [ aStream nextPutAll: '\t' ] ifFalse: [
		v = 8 ifTrue: [ aStream nextPutAll: '\b' ] ifFalse: [
		v = 12 ifTrue: [ aStream nextPutAll: '\f' ] ifFalse: [
		v < 32
			ifTrue: [ aStream nextPutAll: '\u00'; nextPutAll: (v printStringBase: 16 length: 2 padded: true) asLowercase ]
			ifFalse: [ aStream nextPut: c ] ] ] ] ] ] ] ] ].
	aStream nextPut: $"
]

{ #category : 'writing' }
StlJson class >> prettyString: anObject [
	"serde_json::to_string_pretty: two spaces per level, key: value with one space, empty containers as [] and {}."
	^ String streamContents: [ :s | self writePretty: anObject on: s indent: 0 ]
]

{ #category : 'writing' }
StlJson class >> writePretty: anObject on: aStream indent: n [
	| pad inner |
	(anObject isString or: [ anObject isDictionary not and: [ anObject isCollection not ] ])
		ifTrue: [ ^ self write: anObject on: aStream ].
	pad := String new: n * 2 withAll: $ .
	inner := String new: n * 2 + 2 withAll: $ .
	anObject isDictionary ifTrue: [
		anObject isEmpty ifTrue: [ ^ aStream nextPutAll: '{}' ].
		aStream nextPut: ${; lf.
		anObject associations
			do: [ :a |
				aStream nextPutAll: inner.
				self writeString: a key asString on: aStream.
				aStream nextPutAll: ': '.
				self writePretty: a value on: aStream indent: n + 1 ]
			separatedBy: [ aStream nextPut: $,; lf ].
		^ aStream lf; nextPutAll: pad; nextPut: $} ].
	anObject isEmpty ifTrue: [ ^ aStream nextPutAll: '[]' ].
	aStream nextPut: $[; lf.
	anObject
		do: [ :e | aStream nextPutAll: inner. self writePretty: e on: aStream indent: n + 1 ]
		separatedBy: [ aStream nextPut: $,; lf ].
	aStream lf; nextPutAll: pad; nextPut: $]
]

{ #category : 'text' }
StlJson class >> scalar: anObject [
	"The Rust CLI's `scalar`: the text of null, a boolean, a number or a string; nil for a container."
	anObject isNil ifTrue: [ ^ 'null' ].
	anObject == true ifTrue: [ ^ 'true' ].
	anObject == false ifTrue: [ ^ 'false' ].
	anObject isString ifTrue: [ ^ anObject ].
	anObject isNumber ifTrue: [ ^ self string: anObject ].
	^ nil
]

{ #category : 'text' }
StlJson class >> rustLines: aString [
	"str::lines: split at LF, a CR before the LF is dropped (a final CR without an LF after it is kept), no empty
	last line after a final LF."
	| lines start i found |
	lines := OrderedCollection new.
	start := 1.
	[ start <= aString size ] whileTrue: [
		i := aString indexOf: Character lf startingAt: start.
		found := i > 0.
		found ifFalse: [ i := aString size + 1 ].
		lines add: ((found and: [ (i - 1) >= start and: [ (aString at: i - 1) = Character cr ] ])
			ifTrue: [ aString copyFrom: start to: i - 2 ]
			ifFalse: [ aString copyFrom: start to: i - 1 ]).
		start := i + 1 ].
	^ lines
]

{ #category : 'text' }
StlJson class >> textString: anObject [
	"--text: the Rust CLI's `render_text` (indented key/value lines, multi-line strings as blocks)."
	^ String streamContents: [ :s | self renderText: anObject indent: 0 on: s ]
]

{ #category : 'text' }
StlJson class >> renderText: v indent: n on: out [
	| pad |
	pad := String new: n * 2 withAll: $ .
	v isDictionary ifTrue: [
		v keysAndValuesDo: [ :k :val |
			(self scalar: val)
				ifNil: [
					out nextPutAll: pad; nextPutAll: k asString; nextPutAll: ':'; lf.
					self renderText: val indent: n + 1 on: out ]
				ifNotNil: [ :s |
					(s includes: Character lf)
						ifTrue: [
							out nextPutAll: pad; nextPutAll: k asString; nextPutAll: ': |'; lf.
							(self rustLines: s) do: [ :l | out nextPutAll: pad; nextPutAll: '  '; nextPutAll: l; lf ] ]
						ifFalse: [ out nextPutAll: pad; nextPutAll: k asString; nextPutAll: ': '; nextPutAll: s; lf ] ] ].
		^ self ].
	(v isCollection and: [ v isString not ]) ifTrue: [
		(v notEmpty and: [ v allSatisfy: [ :x | (self scalar: x) notNil ] ]) ifTrue: [
			out nextPutAll: pad; nextPut: $[.
			v do: [ :x | out nextPutAll: (self scalar: x) ] separatedBy: [ out nextPutAll: ', ' ].
			out nextPut: $]; lf.
			^ self ].
		v do: [ :item |
			(self scalar: item)
				ifNil: [
					| inner first |
					inner := String streamContents: [ :s | self renderText: item indent: n + 1 on: s ].
					first := true.
					(self rustLines: inner) do: [ :l |
						first
							ifTrue: [ out nextPutAll: pad; nextPutAll: '- '; nextPutAll: l stlTrimLeft; lf. first := false ]
							ifFalse: [ out nextPutAll: l; lf ] ] ]
				ifNotNil: [ :s | out nextPutAll: pad; nextPutAll: '- '; nextPutAll: s; lf ] ].
		^ self ].
	out nextPutAll: pad; nextPutAll: ((self scalar: v) ifNil: [ '' ]); lf
]

{ #category : 'reading' }
StlJson class >> readStrict: aStringOrBytes [
	"serde_json::from_str / from_slice: one JSON value and nothing after it but whitespace, with serde's number
	types (u64/i64 as Integer, everything else as Float); an Error with serde's message otherwise."
	^ StlJsonParser parse: aStringOrBytes ifError: [ :message | self error: message ]
]

{ #category : 'writing' }
StlJson class >> writeFloat: aFloat on: aStream [
	"serde_json's f64 output (zmij: shortest round-trip digits): 0.1, 100.0, 1e+16, 1.5e-7, -0.0; NaN and
	infinities as null."
	| s e exp10 mantissa dot digits point decExp |
	(aFloat isNaN or: [ aFloat isInfinite ]) ifTrue: [ ^ aStream nextPutAll: 'null' ].
	aFloat = 0.0 ifTrue: [ ^ aStream nextPutAll: (aFloat signBit = 1 ifTrue: [ '-0.0' ] ifFalse: [ '0.0' ]) ].
	aFloat < 0 ifTrue: [ aStream nextPut: $- ].
	"Pharo prints the shortest digits that read back to the float, as zmij does: take them and their exponent."
	s := aFloat abs printString.
	e := s indexOf: $e.
	exp10 := e = 0 ifTrue: [ 0 ] ifFalse: [ ((s allButFirst: e) copyWithout: $+) asNumber ].
	mantissa := e = 0 ifTrue: [ s ] ifFalse: [ s first: e - 1 ].
	dot := mantissa indexOf: $..
	dot = 0
		ifTrue: [ digits := mantissa. point := mantissa size ]
		ifFalse: [ digits := (mantissa first: dot - 1) , (mantissa allButFirst: dot). point := dot - 1 ].
	point := point + exp10.
	[ digits size > 1 and: [ digits first = $0 ] ] whileTrue: [ digits := digits allButFirst. point := point - 1 ].
	[ digits size > 1 and: [ digits last = $0 ] ] whileTrue: [ digits := digits allButLast ].
	decExp := point - 1.
	(decExp between: -5 and: 15) ifTrue: [
		digits size - 1 <= decExp ifTrue: [
			^ aStream nextPutAll: digits; nextPutAll: (String new: decExp + 1 - digits size withAll: $0); nextPutAll: '.0' ].
		decExp >= 0 ifTrue: [
			^ aStream nextPutAll: (digits first: decExp + 1); nextPut: $.; nextPutAll: (digits allButFirst: decExp + 1) ].
		^ aStream nextPutAll: '0.'; nextPutAll: (String new: decExp negated - 1 withAll: $0); nextPutAll: digits ].
	aStream nextPut: digits first.
	digits size > 1 ifTrue: [ aStream nextPut: $.; nextPutAll: digits allButFirst ].
	aStream nextPut: $e; nextPut: (decExp >= 0 ifTrue: [ $+ ] ifFalse: [ $- ]); print: decExp abs
]
