"
Strict UTF-8 decoding like Rust's String::from_utf8: every code point is kept. Pharo's ZnUTF8Encoder drops U+FEFF
wherever it appears, which would remove a file's byte order mark (and U+FEFF inside strings) on save.
Invalid input signals ZnInvalidUTF8, like the Zn decoder.
"
Class {
	#name : 'StlUtf8',
	#superclass : 'Object',
	#package : 'StLiveControl'
}

{ #category : 'decoding' }
StlUtf8 class >> decode: aByteArray [
	| in |
	(aByteArray allSatisfy: [ :b | b < 128 ]) ifTrue: [ ^ aByteArray asString ].
	in := aByteArray readStream.
	^ String streamContents: [ :out | [ in atEnd ] whileFalse: [ out nextPut: (Character value: (self nextCodePoint: in)) ] ]
]

{ #category : 'decoding' }
StlUtf8 class >> nextCodePoint: in [
	| byte code count min |
	byte := in next.
	byte < 128 ifTrue: [ ^ byte ].
	(byte bitAnd: 2r11100000) = 2r11000000 ifTrue: [ code := byte bitAnd: 2r00011111. count := 1. min := 128 ].
	(byte bitAnd: 2r11110000) = 2r11100000 ifTrue: [ code := byte bitAnd: 2r00001111. count := 2. min := 2048 ].
	(byte bitAnd: 2r11111000) = 2r11110000 ifTrue: [ code := byte bitAnd: 2r00000111. count := 3. min := 65536 ].
	code ifNil: [ ^ ZnInvalidUTF8 signal: 'illegal leading byte' ].
	count timesRepeat: [
		| next |
		next := in next ifNil: [ ^ ZnInvalidUTF8 signal: 'incomplete sequence' ].
		(next bitAnd: 2r11000000) = 2r10000000 ifFalse: [ ^ ZnInvalidUTF8 signal: 'illegal continuation byte' ].
		code := (code bitShift: 6) + (next bitAnd: 2r00111111) ].
	(code < min or: [ code > 16r10FFFF or: [ code between: 16rD800 and: 16rDFFF ] ])
		ifTrue: [ ^ ZnInvalidUTF8 signal: 'overlong, surrogate or out of range' ].
	^ code
]

{ #category : 'decoding' }
StlUtf8 class >> decodeLossy: aByteArray [
	"String::from_utf8_lossy: each maximal invalid prefix of a sequence becomes one U+FFFD (Utf8Chunks)."
	| n i |
	(aByteArray allSatisfy: [ :b | b < 128 ]) ifTrue: [ ^ aByteArray asString ].
	n := aByteArray size.
	i := 1.
	^ String streamContents: [ :out |
		[ i <= n ] whileTrue: [
			| b count lo hi code j complete |
			b := aByteArray at: i.
			b < 128
				ifTrue: [ out nextPut: (Character value: b). i := i + 1 ]
				ifFalse: [
					count := 0. lo := 16r80. hi := 16rBF.
					(b between: 16rC2 and: 16rDF) ifTrue: [ count := 1 ].
					(b between: 16rE0 and: 16rEF) ifTrue: [ count := 2 ].
					(b between: 16rF0 and: 16rF4) ifTrue: [ count := 3 ].
					b = 16rE0 ifTrue: [ lo := 16rA0 ].
					b = 16rED ifTrue: [ hi := 16r9F ].
					b = 16rF0 ifTrue: [ lo := 16r90 ].
					b = 16rF4 ifTrue: [ hi := 16r8F ].
					count = 0
						ifTrue: [ out nextPut: (Character value: 16rFFFD). i := i + 1 ]
						ifFalse: [
							code := b bitAnd: (#( 16r1F 16r0F 16r07 ) at: count).
							j := i + 1.
							complete := true.
							1 to: count do: [ :k |
								complete ifTrue: [
									| c |
									c := j <= n ifTrue: [ aByteArray at: j ] ifFalse: [ nil ].
									(c notNil and: [ k = 1 ifTrue: [ c between: lo and: hi ] ifFalse: [ c between: 16r80 and: 16rBF ] ])
										ifTrue: [ code := (code bitShift: 6) + (c bitAnd: 16r3F). j := j + 1 ]
										ifFalse: [ complete := false ] ] ].
							out nextPut: (Character value: (complete ifTrue: [ code ] ifFalse: [ 16rFFFD ])).
							i := j ] ] ] ]
]

{ #category : 'decoding' }
StlUtf8 class >> decodeOrNil: aByteArray [
	"String::from_utf8(..).ok()"
	^ [ self decode: aByteArray ] on: ZnInvalidUTF8 do: [ :e | e return: nil ]
]
