"
serde_json (1.0.151, as built into the Rust CLI: no float_roundtrip, no arbitrary_precision, recursion limit 128)
for the control image. A port of its parser (src/de.rs, src/read.rs: SliceRead), working on bytes like
serde_json::from_slice:

* `parse:ifError:` answers the serde_json::Value as plain objects (OrderedDictionary, Array, String, Integer for
  u64/i64, Float for f64 with serde's own decimal-to-float conversion, true/false/nil), or the value of the block
  with serde's error message ('EOF while parsing a string at line 1 column 23'); positions count bytes as serde does.
* `messageFor:` answers only the message (nil for valid JSON).
* `canonical:` is the fast path for printing a work image's answer: the bytes serde_json::to_string would print for
  it, without building objects, or nil when the answer needs the full route (anything but compact JSON with integers,
  or not valid). Work images write their answers with STON, which escapes some characters differently.

Ported from serde_json 1.0.151 (src/de.rs, src/read.rs), (c) David Tolnay, Erick Tryzelaar and contributors,
MIT licence; modified. See THIRD-PARTY-NOTICES.
"
Class {
	#name : 'StlJsonParser',
	#superclass : 'Object',
	#instVars : [
		'bytes',
		'size',
		'pos',
		'depth',
		'failure'
	],
	#classVars : [
		'Pow10',
		'StringStops',
		'BackslashStop'
	],
	#package : 'StLiveControl'
}

{ #category : 'checking' }
StlJsonParser class >> messageFor: aStringOrBytes [
	self parse: aStringOrBytes ifError: [ :message | ^ message ].
	^ nil
]

{ #category : 'parsing' }
StlJsonParser class >> parse: aStringOrBytes ifError: aBlock [
	"serde_json::from_slice::<Value> (a String is taken as its UTF-8 bytes, as from_str)."
	^ self new
		parse: (aStringOrBytes isString ifTrue: [ aStringOrBytes utf8Encoded ] ifFalse: [ aStringOrBytes asByteArray ])
		ifError: aBlock
]

{ #category : 'numbers' }
StlJsonParser class >> pow10 [
	"serde_json's POW10 table: 1e0 .. 1e308 as f64."
	^ Pow10 ifNil: [ Pow10 := (0 to: 308) collect: [ :k | (10 raisedTo: k) asFloat ] ]
]

{ #category : 'parsing' }
StlJsonParser >> parse: aByteArray ifError: aBlock [
	| value |
	bytes := aByteArray.
	size := bytes size.
	pos := 0.
	depth := 128.
	failure := [ :message :index | ^ aBlock value: (self message: message at: index) ].
	value := self parseValue.
	"Deserializer::end"
	self skipWhitespace ifNotNil: [ :c | self peekError: 'trailing characters' ].
	^ value
]

{ #category : 'errors' }
StlJsonParser >> message: aString at: anIndex [
	"serde's Display of a syntax error: Position of byte index anIndex (SliceRead::position_of_index)."
	| line start |
	line := 1.
	start := 0.
	1 to: anIndex do: [ :k | (bytes at: k) = 10 ifTrue: [ line := line + 1. start := k ] ].
	^ aString , ' at line ' , line printString , ' column ' , (anIndex - start) printString
]

{ #category : 'errors' }
StlJsonParser >> error: aString [
	"Deserializer::error: at the byte last read."
	failure value: aString value: pos
]

{ #category : 'errors' }
StlJsonParser >> peekError: aString [
	"Deserializer::peek_error: at the byte peeked at."
	failure value: aString value: (pos + 1 min: size)
]

{ #category : 'reading' }
StlJsonParser >> peek [
	^ pos < size ifTrue: [ bytes at: pos + 1 ] ifFalse: [ nil ]
]

{ #category : 'reading' }
StlJsonParser >> nextByte [
	pos < size ifFalse: [ ^ nil ].
	pos := pos + 1.
	^ bytes at: pos
]

{ #category : 'reading' }
StlJsonParser >> skipWhitespace [
	"parse_whitespace: the next byte that is not space, LF, TAB or CR (not consumed), nil at the end."
	| c |
	[ pos < size and: [ (c := bytes at: pos + 1) = 32 or: [ c = 10 or: [ c = 9 or: [ c = 13 ] ] ] ] ]
		whileTrue: [ pos := pos + 1 ].
	^ self peek
]

{ #category : 'parsing' }
StlJsonParser >> parseValue [
	"deserialize_any"
	| c value |
	c := self skipWhitespace.
	c ifNil: [ ^ self peekError: 'EOF while parsing a value' ].
	c = 110 ifTrue: [ pos := pos + 1. self ident: 'ull'. ^ nil ].
	c = 116 ifTrue: [ pos := pos + 1. self ident: 'rue'. ^ true ].
	c = 102 ifTrue: [ pos := pos + 1. self ident: 'alse'. ^ false ].
	c = 45 ifTrue: [ pos := pos + 1. ^ self integer: false ].
	(c between: 48 and: 57) ifTrue: [ ^ self integer: true ].
	c = 34 ifTrue: [ pos := pos + 1. ^ self string ].
	(c = 91 or: [ c = 123 ]) ifFalse: [ ^ self peekError: 'expected value' ].
	depth := depth - 1.
	depth = 0 ifTrue: [ ^ self peekError: 'recursion limit exceeded' ].
	pos := pos + 1.
	c = 91
		ifTrue: [
			value := self listElements.
			depth := depth + 1.
			self endSeq ]
		ifFalse: [
			value := self mapEntries.
			depth := depth + 1.
			self endMap ].
	^ value
]

{ #category : 'parsing' }
StlJsonParser >> ident: aString [
	"parse_ident"
	aString do: [ :ch |
		| b |
		b := self nextByte.
		b ifNil: [ ^ self error: 'EOF while parsing a value' ].
		b = ch asInteger ifFalse: [ ^ self error: 'expected ident' ] ]
]

{ #category : 'parsing' }
StlJsonParser >> listElements [
	"SeqAccess::next_element_seed, until the closing bracket (not consumed)."
	| items first c |
	items := OrderedCollection new.
	first := true.
	[ c := self skipWhitespace.
	c ifNil: [ ^ self peekError: 'EOF while parsing a list' ].
	c = 93 ifTrue: [ ^ items asArray ].
	first
		ifTrue: [ first := false ]
		ifFalse: [
			c = 44 ifFalse: [ ^ self peekError: 'expected `,` or `]`' ].
			pos := pos + 1.
			c := self skipWhitespace.
			c ifNil: [ ^ self peekError: 'EOF while parsing a value' ].
			c = 93 ifTrue: [ ^ self peekError: 'trailing comma' ] ].
	items add: self parseValue ] repeat
]

{ #category : 'parsing' }
StlJsonParser >> endSeq [
	| c |
	c := self skipWhitespace.
	c = 93 ifTrue: [ ^ pos := pos + 1 ].
	c = 44 ifTrue: [
		pos := pos + 1.
		^ self skipWhitespace = 93
			ifTrue: [ self peekError: 'trailing comma' ]
			ifFalse: [ self peekError: 'trailing characters' ] ].
	c ifNil: [ ^ self peekError: 'EOF while parsing a list' ].
	self peekError: 'trailing characters'
]

{ #category : 'parsing' }
StlJsonParser >> mapEntries [
	"MapAccess: keys and values until the closing brace (not consumed). A repeated key keeps its first place and
	takes the last value, as serde_json's Map (IndexMap) with preserve_order."
	| map first c key |
	map := OrderedDictionary new.
	first := true.
	[ c := self skipWhitespace.
	c ifNil: [ ^ self peekError: 'EOF while parsing an object' ].
	c = 125 ifTrue: [ ^ map ].
	first
		ifTrue: [
			first := false.
			c = 34 ifFalse: [ ^ self peekError: 'key must be a string' ] ]
		ifFalse: [
			c = 44 ifFalse: [ ^ self peekError: 'expected `,` or `}`' ].
			pos := pos + 1.
			c := self skipWhitespace.
			c ifNil: [ ^ self peekError: 'EOF while parsing a value' ].
			c = 125 ifTrue: [ ^ self peekError: 'trailing comma' ].
			c = 34 ifFalse: [ ^ self peekError: 'key must be a string' ] ].
	pos := pos + 1.
	key := self string.
	"parse_object_colon"
	c := self skipWhitespace.
	c ifNil: [ ^ self peekError: 'EOF while parsing an object' ].
	c = 58 ifFalse: [ ^ self peekError: 'expected `:`' ].
	pos := pos + 1.
	map at: key put: self parseValue ] repeat
]

{ #category : 'parsing' }
StlJsonParser >> endMap [
	| c |
	c := self skipWhitespace.
	c = 125 ifTrue: [ ^ pos := pos + 1 ].
	c = 44 ifTrue: [ ^ self peekError: 'trailing comma' ].
	c ifNil: [ ^ self peekError: 'EOF while parsing an object' ].
	self peekError: 'trailing characters'
]

{ #category : 'strings' }
StlJsonParser >> string [
	"SliceRead::parse_str_bytes after the opening quote; the content must be UTF-8 (checked at the closing quote)."
	| start buffer b raw |
	start := pos + 1.
	buffer := nil.
	[ [ pos < size and: [ (b := bytes at: pos + 1) ~= 34 and: [ b ~= 92 and: [ b >= 32 ] ] ] ] whileTrue: [ pos := pos + 1 ].
	pos = size ifTrue: [ ^ self error: 'EOF while parsing a string' ].
	b := bytes at: pos + 1.
	b = 34 ifTrue: [
		raw := bytes copyFrom: start to: pos.
		pos := pos + 1.
		buffer ifNotNil: [ raw := buffer nextPutAll: raw; contents ].
		^ [ StlUtf8 decode: raw ] on: Error do: [ :e | self error: 'invalid unicode code point' ] ].
	b = 92
		ifTrue: [
			buffer ifNil: [ buffer := WriteStream on: (ByteArray new: 64) ].
			buffer nextPutAll: (bytes copyFrom: start to: pos).
			pos := pos + 1.
			self escapeInto: buffer.
			start := pos + 1 ]
		ifFalse: [
			pos := pos + 1.
			^ self error: 'control character (\u0000-\u001F) found while parsing a string' ] ] repeat
]

{ #category : 'strings' }
StlJsonParser >> escapeInto: aStream [
	"parse_escape, after the backslash."
	| b |
	b := self nextByte.
	b ifNil: [ ^ self error: 'EOF while parsing a string' ].
	(b = 34 or: [ b = 92 or: [ b = 47 ] ]) ifTrue: [ ^ aStream nextPut: b ].
	b = 98 ifTrue: [ ^ aStream nextPut: 8 ].
	b = 102 ifTrue: [ ^ aStream nextPut: 12 ].
	b = 110 ifTrue: [ ^ aStream nextPut: 10 ].
	b = 114 ifTrue: [ ^ aStream nextPut: 13 ].
	b = 116 ifTrue: [ ^ aStream nextPut: 9 ].
	b = 117 ifTrue: [ ^ self unicodeEscapeInto: aStream ].
	self error: 'invalid escape'
]

{ #category : 'strings' }
StlJsonParser >> unicodeEscapeInto: aStream [
	"parse_unicode_escape (validating: surrogates must come in pairs)."
	| n n2 c |
	n := self hexEscape.
	(n between: 16rDC00 and: 16rDFFF) ifTrue: [ ^ self error: 'lone leading surrogate in hex escape' ].
	(n between: 16rD800 and: 16rDBFF) ifFalse: [ ^ self class putUtf8: n on: aStream ].
	c := self peek.
	c ifNil: [ ^ self error: 'EOF while parsing a string' ].
	pos := pos + 1.
	c = 92 ifFalse: [ ^ self error: 'unexpected end of hex escape' ].
	c := self peek.
	c ifNil: [ ^ self error: 'EOF while parsing a string' ].
	pos := pos + 1.
	c = 117 ifFalse: [ ^ self error: 'unexpected end of hex escape' ].
	n2 := self hexEscape.
	(n2 between: 16rDC00 and: 16rDFFF) ifFalse: [ ^ self error: 'lone leading surrogate in hex escape' ].
	self class putUtf8: ((n - 16rD800) bitShift: 10) + (n2 - 16rDC00) + 16r10000 on: aStream
]

{ #category : 'strings' }
StlJsonParser >> hexEscape [
	"SliceRead::decode_hex_escape: four hex digits."
	| n ok |
	pos + 4 <= size ifFalse: [
		pos := size.
		^ self error: 'EOF while parsing a string' ].
	n := 0.
	ok := true.
	1 to: 4 do: [ :k |
		(self class hexValue: (bytes at: pos + k))
			ifNil: [ ok := false ]
			ifNotNil: [ :d | n := n * 16 + d ] ].
	pos := pos + 4.
	ok ifFalse: [ ^ self error: 'invalid escape' ].
	^ n
]

{ #category : 'strings' }
StlJsonParser class >> hexValue: aByte [
	(aByte between: 48 and: 57) ifTrue: [ ^ aByte - 48 ].
	(aByte between: 65 and: 70) ifTrue: [ ^ aByte - 55 ].
	(aByte between: 97 and: 102) ifTrue: [ ^ aByte - 87 ].
	^ nil
]

{ #category : 'strings' }
StlJsonParser class >> putUtf8: aCodePoint on: aStream [
	aCodePoint < 16r80 ifTrue: [ ^ aStream nextPut: aCodePoint ].
	aCodePoint < 16r800 ifTrue: [
		^ aStream
			nextPut: 16rC0 + (aCodePoint bitShift: -6);
			nextPut: 16r80 + (aCodePoint bitAnd: 16r3F) ].
	aCodePoint < 16r10000 ifTrue: [
		^ aStream
			nextPut: 16rE0 + (aCodePoint bitShift: -12);
			nextPut: 16r80 + ((aCodePoint bitShift: -6) bitAnd: 16r3F);
			nextPut: 16r80 + (aCodePoint bitAnd: 16r3F) ].
	aStream
		nextPut: 16rF0 + (aCodePoint bitShift: -18);
		nextPut: 16r80 + ((aCodePoint bitShift: -12) bitAnd: 16r3F);
		nextPut: 16r80 + ((aCodePoint bitShift: -6) bitAnd: 16r3F);
		nextPut: 16r80 + (aCodePoint bitAnd: 16r3F)
]

{ #category : 'numbers' }
StlJsonParser >> integer: positive [
	"parse_integer (after a minus sign when not positive)."
	| b significand |
	b := self nextByte.
	b ifNil: [ ^ self error: 'EOF while parsing a value' ].
	b = 48 ifTrue: [
		((self peek ifNil: [ 0 ]) between: 48 and: 57) ifTrue: [ ^ self peekError: 'invalid number' ].
		^ self number: positive significand: 0 ].
	(b between: 49 and: 57) ifFalse: [ ^ self error: 'invalid number' ].
	significand := b - 48.
	[ | c |
	c := self peek ifNil: [ 0 ].
	(c between: 48 and: 57) ifFalse: [ ^ self number: positive significand: significand ].
	significand * 10 + (c - 48) > self class u64Max ifTrue: [ ^ self longInteger: positive significand: significand ].
	pos := pos + 1.
	significand := significand * 10 + (c - 48) ] repeat
]

{ #category : 'numbers' }
StlJsonParser class >> u64Max [
	^ 18446744073709551615
]

{ #category : 'numbers' }
StlJsonParser >> number: positive significand: significand [
	"parse_number: u64, i64, or f64 (also for -0 and below i64::MIN)."
	| c |
	c := self peek ifNil: [ 0 ].
	c = 46 ifTrue: [ ^ self decimal: positive significand: significand exponent: 0 ].
	(c = 101 or: [ c = 69 ]) ifTrue: [ ^ self exponent: positive significand: significand start: 0 ].
	positive ifTrue: [ ^ significand ].
	significand = 0 ifTrue: [ ^ 0.0 negated ].
	significand <= (2 raisedTo: 63) ifTrue: [ ^ significand negated ].
	^ significand asFloat negated
]

{ #category : 'numbers' }
StlJsonParser >> decimal: positive significand: aSignificand exponent: before [
	"parse_decimal, at the decimal point."
	| significand after c |
	pos := pos + 1.
	significand := aSignificand.
	after := 0.
	[ c := self peek ifNil: [ 0 ].
	c between: 48 and: 57 ] whileTrue: [
		significand * 10 + (c - 48) > self class u64Max ifTrue: [
			^ self decimalOverflow: positive significand: significand exponent: before + after ].
		pos := pos + 1.
		significand := significand * 10 + (c - 48).
		after := after - 1 ].
	after = 0 ifTrue: [
		^ self peek
			ifNil: [ self peekError: 'EOF while parsing a value' ]
			ifNotNil: [ :x | self peekError: 'invalid number' ] ].
	(c = 101 or: [ c = 69 ]) ifTrue: [ ^ self exponent: positive significand: significand start: before + after ].
	^ self f64: positive significand: significand exponent: before + after
]

{ #category : 'numbers' }
StlJsonParser >> decimalOverflow: positive significand: significand exponent: exponent [
	| c |
	[ c := self peek ifNil: [ 0 ].
	c between: 48 and: 57 ] whileTrue: [ pos := pos + 1 ].
	(c = 101 or: [ c = 69 ]) ifTrue: [ ^ self exponent: positive significand: significand start: exponent ].
	^ self f64: positive significand: significand exponent: exponent
]

{ #category : 'numbers' }
StlJsonParser >> longInteger: positive significand: significand [
	"parse_long_integer (without float_roundtrip): further digits only raise the exponent."
	| exponent c |
	exponent := 0.
	[ c := self peek ifNil: [ 0 ].
	c between: 48 and: 57 ] whileTrue: [
		pos := pos + 1.
		exponent := exponent + 1 ].
	c = 46 ifTrue: [ ^ self decimal: positive significand: significand exponent: exponent ].
	(c = 101 or: [ c = 69 ]) ifTrue: [ ^ self exponent: positive significand: significand start: exponent ].
	^ self f64: positive significand: significand exponent: exponent
]

{ #category : 'numbers' }
StlJsonParser >> exponent: positive significand: significand start: start [
	"parse_exponent, at the e."
	| c positiveExp b exp final |
	pos := pos + 1.
	c := self peek ifNil: [ 0 ].
	positiveExp := true.
	c = 43 ifTrue: [ pos := pos + 1 ].
	c = 45 ifTrue: [ pos := pos + 1. positiveExp := false ].
	b := self nextByte.
	b ifNil: [ ^ self error: 'EOF while parsing a value' ].
	(b between: 48 and: 57) ifFalse: [ ^ self error: 'invalid number' ].
	exp := b - 48.
	[ c := self peek ifNil: [ 0 ].
	c between: 48 and: 57 ] whileTrue: [
		pos := pos + 1.
		exp * 10 + (c - 48) > 2147483647 ifTrue: [
			"parse_exponent_overflow"
			(significand ~= 0 and: [ positiveExp ]) ifTrue: [ ^ self error: 'number out of range' ].
			[ (self peek ifNil: [ 0 ]) between: 48 and: 57 ] whileTrue: [ pos := pos + 1 ].
			^ positive ifTrue: [ 0.0 ] ifFalse: [ 0.0 negated ] ].
		exp := exp * 10 + (c - 48) ].
	final := positiveExp ifTrue: [ start + exp ] ifFalse: [ start - exp ].
	final := (final max: -2147483648) min: 2147483647.
	^ self f64: positive significand: significand exponent: final
]

{ #category : 'numbers' }
StlJsonParser >> f64: positive significand: significand exponent: anExponent [
	"f64_from_parts without float_roundtrip: the significand as f64, multiplied or divided by POW10."
	| f exponent table |
	table := self class pow10.
	f := significand asFloat.
	exponent := anExponent.
	[ exponent abs <= 308
		ifTrue: [
			exponent >= 0
				ifTrue: [
					f := f * (table at: exponent + 1).
					f isInfinite ifTrue: [ ^ self error: 'number out of range' ] ]
				ifFalse: [ f := f / (table at: exponent negated + 1) ].
			true ]
		ifFalse: [
			f = 0.0
				ifTrue: [ true ]
				ifFalse: [
					exponent >= 0 ifTrue: [ ^ self error: 'number out of range' ].
					f := f / (table at: 309).
					exponent := exponent + 308.
					false ] ] ] whileFalse.
	^ positive ifTrue: [ f ] ifFalse: [ f negated ]
]

{ #category : 'fast path' }
StlJsonParser class >> canonical: in [
	"The bytes serde_json::to_string prints for the JSON in `in` (a ByteArray), when `in` is compact JSON (no
	whitespace outside strings) whose numbers are all integers that serde reads as u64/i64: `in` itself, or a copy
	with the string escapes rewritten as serde writes them. nil otherwise (other numbers, whitespace, invalid JSON,
	nesting at serde's recursion limit, a key written with an escape or a repeated key, which serde merges): such an
	answer takes the full route (parse, then StlJson)."
	| n i b state stack keys sp out copied |
	n := in size.
	i := 0.
	"states: 0 value, 1 key or }, 2 key, 3 colon, 4 comma or close, 5 value or ]"
	state := 0.
	stack := ByteArray new: 128.
	keys := Array new: 128.
	sp := 0.
	out := nil.
	copied := 0.
	[ i < n ] whileTrue: [
		b := in at: i + 1.
		state = 4
			ifTrue: [
				sp = 0 ifTrue: [ ^ nil ].
				b = 44
					ifTrue: [ state := (stack at: sp) = 1 ifTrue: [ 2 ] ifFalse: [ 0 ] ]
					ifFalse: [
						(b = 125 and: [ (stack at: sp) = 1 ]) | (b = 93 and: [ (stack at: sp) = 2 ]) ifFalse: [ ^ nil ].
						sp := sp - 1 ].
				i := i + 1 ]
			ifFalse: [
				state = 3
					ifTrue: [
						b = 58 ifFalse: [ ^ nil ].
						i := i + 1.
						state := 0 ]
					ifFalse: [
						(state = 1 and: [ b = 125 ]) | (state = 5 and: [ b = 93 ])
							ifTrue: [
								sp := sp - 1.
								i := i + 1.
								state := 4 ]
							ifFalse: [
								(state = 1 or: [ state = 2 ]) & (b ~= 34) ifTrue: [ ^ nil ].
								b = 34
									ifTrue: [
										| r |
										r := self canonicalString: in from: i + 1 into: [ :rewriteFrom :rewriteTo :replacement |
											out ifNil: [ out := WriteStream on: (ByteArray new: n + 16) ].
											out next: rewriteFrom - copied - 1 putAll: in startingAt: copied + 1.
											out nextPutAll: replacement.
											copied := rewriteTo ].
										r ifNil: [ ^ nil ].
										(state = 1 or: [ state = 2 ]) ifTrue: [
											| key |
											key := in copyFrom: i + 1 to: r.
											(ByteString findFirstInString: key inSet: self backslashStop startingAt: 1) > 0 ifTrue: [ ^ nil ].
											"the keys seen in this object: a list while short (cheaper than a Set), then a Set"
											(keys at: sp) ifNil: [ keys at: sp put: OrderedCollection new ].
											((keys at: sp) includes: key) ifTrue: [ ^ nil ].
											(keys at: sp) add: key.
											((keys at: sp) size = 16 and: [ (keys at: sp) isSequenceable ]) ifTrue: [
												keys at: sp put: (keys at: sp) asSet ] ].
										i := r.
										state := (state = 1 or: [ state = 2 ]) ifTrue: [ 3 ] ifFalse: [ 4 ] ]
									ifFalse: [
										(b = 123 or: [ b = 91 ])
											ifTrue: [
												sp = 127 ifTrue: [ ^ nil ].
												sp := sp + 1.
												stack at: sp put: (b = 123 ifTrue: [ 1 ] ifFalse: [ 2 ]).
												keys at: sp put: nil.
												i := i + 1.
												state := b = 123 ifTrue: [ 1 ] ifFalse: [ 5 ] ]
											ifFalse: [
												i := (self canonicalScalar: in from: i + 1) ifNil: [ ^ nil ].
												state := 4 ] ] ] ] ] ].
	(state = 4 and: [ sp = 0 ]) ifFalse: [ ^ nil ].
	out ifNil: [ ^ in ].
	out next: n - copied putAll: in startingAt: copied + 1.
	^ out contents
]

{ #category : 'fast path' }
StlJsonParser class >> canonicalScalar: in from: start [
	"true, false, null or an integer serde keeps as u64/i64 (at most 18 digits, no -0) at index start; answer the
	index of its last byte, or nil."
	| n j digits |
	n := in size.
	#( 'true' 'false' 'null' ) do: [ :word |
		(in at: start) = word first asInteger ifTrue: [
			start + word size - 1 <= n ifFalse: [ ^ nil ].
			word doWithIndex: [ :ch :k | (in at: start + k - 1) = ch asInteger ifFalse: [ ^ nil ] ].
			^ start + word size - 1 ] ].
	j := start.
	(in at: j) = 45 ifTrue: [ j := j + 1 ].
	(j <= n and: [ (in at: j) between: 48 and: 57 ]) ifFalse: [ ^ nil ].
	(in at: j) = 48
		ifTrue: [
			(in at: start) = 45 ifTrue: [ ^ nil ].
			j := j + 1 ]
		ifFalse: [
			digits := 0.
			[ j <= n and: [ (in at: j) between: 48 and: 57 ] ] whileTrue: [ j := j + 1. digits := digits + 1 ].
			digits > 18 ifTrue: [ ^ nil ] ].
	(j <= n and: [ #( 46 101 69 ) includes: (in at: j) ]) ifTrue: [ ^ nil ].
	(j <= n and: [ (in at: j) between: 48 and: 57 ]) ifTrue: [ ^ nil ].
	^ j - 1
]

{ #category : 'fast path' }
StlJsonParser class >> canonicalString: in from: start into: rewriteBlock [
	"The string whose opening quote is at index start. Escapes that serde writes differently are reported to
	rewriteBlock (first index, last index, the bytes serde writes). Answer the index of the closing quote, or nil
	when the string is not valid or its escapes are not simple."
	| n i b |
	n := in size.
	i := start + 1.
	[ i <= n ] whileTrue: [
		"plain ASCII runs are skipped by a primitive: the next quote, backslash, control or non-ASCII byte"
		i := ByteString findFirstInString: in inSet: self stringStops startingAt: i.
		i = 0 ifTrue: [ ^ nil ].
		b := in at: i.
		b = 34 ifTrue: [ ^ i ].
		b < 32 ifTrue: [ ^ nil ].
		b = 92
			ifTrue: [
				| e |
				i + 1 <= n ifFalse: [ ^ nil ].
				e := in at: i + 1.
				(e = 34 or: [ e = 92 or: [ e = 110 or: [ e = 116 or: [ e = 114 or: [ e = 98 or: [ e = 102 ] ] ] ] ] ])
					ifTrue: [ i := i + 2 ]
					ifFalse: [
						e = 47
							ifTrue: [
								rewriteBlock value: i value: i + 1 value: #[ 47 ].
								i := i + 2 ]
							ifFalse: [
								| cp last replacement |
								e = 117 ifFalse: [ ^ nil ].
								cp := self hex4: in at: i + 2.
								cp ifNil: [ ^ nil ].
								last := i + 5.
								(cp between: 16rDC00 and: 16rDFFF) ifTrue: [ ^ nil ].
								(cp between: 16rD800 and: 16rDBFF) ifTrue: [
									| low |
									(last + 2 <= n and: [ (in at: last + 1) = 92 and: [ (in at: last + 2) = 117 ] ]) ifFalse: [ ^ nil ].
									low := (self hex4: in at: last + 3) ifNil: [ ^ nil ].
									(low between: 16rDC00 and: 16rDFFF) ifFalse: [ ^ nil ].
									cp := ((cp - 16rD800) bitShift: 10) + (low - 16rDC00) + 16r10000.
									last := last + 6 ].
								replacement := self serdeEscape: cp.
								replacement = (in copyFrom: i to: last) ifFalse: [
									rewriteBlock value: i value: last value: replacement ].
								i := last + 1 ] ] ]
			ifFalse: [
				b < 128
					ifTrue: [ i := i + 1 ]
					ifFalse: [ i := ((self utf8End: in at: i) ifNil: [ ^ nil ]) + 1 ] ] ].
	^ nil
]

{ #category : 'fast path' }
StlJsonParser class >> backslashStop [
	^ BackslashStop ifNil: [ BackslashStop := (ByteArray new: 256) at: 93 put: 1; yourself ]
]

{ #category : 'fast path' }
StlJsonParser class >> stringStops [
	"findFirstInString:inSet: map (index byte + 1): the bytes canonicalString: has to look at."
	^ StringStops ifNil: [
		| m |
		m := ByteArray new: 256.
		0 to: 31 do: [ :k | m at: k + 1 put: 1 ].
		128 to: 255 do: [ :k | m at: k + 1 put: 1 ].
		m at: 35 put: 1; at: 93 put: 1.
		StringStops := m ]
]

{ #category : 'fast path' }
StlJsonParser class >> hex4: in at: start [
	| v |
	start + 3 <= in size ifFalse: [ ^ nil ].
	v := 0.
	start to: start + 3 do: [ :k | v := v * 16 + ((self hexValue: (in at: k)) ifNil: [ ^ nil ]) ].
	^ v
]

{ #category : 'fast path' }
StlJsonParser class >> serdeEscape: aCodePoint [
	"How serde_json writes this character inside a string."
	| s |
	aCodePoint = 34 ifTrue: [ ^ #[ 92 34 ] ].
	aCodePoint = 92 ifTrue: [ ^ #[ 92 92 ] ].
	aCodePoint < 32 ifFalse: [ ^ (WriteStream on: (ByteArray new: 4)) in: [ :w | self putUtf8: aCodePoint on: w. w contents ] ].
	aCodePoint = 8 ifTrue: [ ^ #[ 92 98 ] ].
	aCodePoint = 9 ifTrue: [ ^ #[ 92 116 ] ].
	aCodePoint = 10 ifTrue: [ ^ #[ 92 110 ] ].
	aCodePoint = 12 ifTrue: [ ^ #[ 92 102 ] ].
	aCodePoint = 13 ifTrue: [ ^ #[ 92 114 ] ].
	s := '\u00' , ((aCodePoint printStringBase: 16 length: 2 padded: true) asLowercase).
	^ s asByteArray
]

{ #category : 'fast path' }
StlJsonParser class >> utf8End: in at: i [
	"The index of the last byte of the well-formed UTF-8 sequence starting at i (as str::from_utf8 accepts it), or nil."
	| b n need lo hi |
	n := in size.
	b := in at: i.
	(b between: 16rC2 and: 16rDF) ifTrue: [ need := 1. lo := 16r80. hi := 16rBF ].
	b = 16rE0 ifTrue: [ need := 2. lo := 16rA0. hi := 16rBF ].
	((b between: 16rE1 and: 16rEC) or: [ b between: 16rEE and: 16rEF ]) ifTrue: [ need := 2. lo := 16r80. hi := 16rBF ].
	b = 16rED ifTrue: [ need := 2. lo := 16r80. hi := 16r9F ].
	b = 16rF0 ifTrue: [ need := 3. lo := 16r90. hi := 16rBF ].
	(b between: 16rF1 and: 16rF3) ifTrue: [ need := 3. lo := 16r80. hi := 16rBF ].
	b = 16rF4 ifTrue: [ need := 3. lo := 16r80. hi := 16r8F ].
	need ifNil: [ ^ nil ].
	i + need <= n ifFalse: [ ^ nil ].
	((in at: i + 1) between: lo and: hi) ifFalse: [ ^ nil ].
	i + 2 to: i + need do: [ :k | ((in at: k) between: 16r80 and: 16rBF) ifFalse: [ ^ nil ] ].
	^ i + need
]
