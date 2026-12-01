"
Tonel text handling for save and drift, ported function by function from the Rust client's src/save.rs, so that both
write byte-identical files. Everything here is a pure function on strings (class side).

Conventions of the port:
- Text positions are 1-based; a span is (start, stop+1), like Rust's byte ranges but in characters.
- `linesOf:` is Rust's str::lines (split at LF, a trailing CR dropped per line, no last empty line).
- Ordering of keys and paths uses `before:` (UTF-8 byte order), Rust's BTreeMap order.
"
Class {
	#name : 'StlTonel',
	#superclass : 'Object',
	#package : 'StLiveControl'
}

{ #category : 'strings' }
StlTonel class >> lf [
	^ String with: Character lf
]

{ #category : 'strings' }
StlTonel class >> norm: aString [
	"Line endings to LF, trailing whitespace removed."
	^ ((aString copyReplaceAll: String crlf with: self lf) copyReplaceAll: String cr with: self lf) stlTrimRight
]

{ #category : 'strings' }
StlTonel class >> linesOf: aString [
	| lines start i |
	lines := OrderedCollection new.
	start := 1.
	[ start <= aString size ] whileTrue: [
		i := aString indexOf: Character lf startingAt: start.
		i = 0 ifTrue: [ i := aString size + 1 ].
		lines add: (self withoutTrailingCr: (aString copyFrom: start to: i - 1)).
		start := i + 1 ].
	^ lines
]

{ #category : 'strings' }
StlTonel class >> withoutTrailingCr: aString [
	^ (aString notEmpty and: [ aString last = Character cr ])
		ifTrue: [ aString allButLast ]
		ifFalse: [ aString ]
]

{ #category : 'strings' }
StlTonel class >> words: aString [
	"Rust split_whitespace."
	^ aString stlWords
]

{ #category : 'strings' }
StlTonel class >> join: aCollection with: aSeparator [
	^ String streamContents: [ :s | aCollection do: [ :e | s nextPutAll: e ] separatedBy: [ s nextPutAll: aSeparator ] ]
]

{ #category : 'strings' }
StlTonel class >> trimEnd: aString matching: aCharacter [
	"Rust trim_end_matches(c)."
	| n |
	n := aString size.
	[ n > 0 and: [ (aString at: n) = aCharacter ] ] whileTrue: [ n := n - 1 ].
	^ aString first: n
]

{ #category : 'strings' }
StlTonel class >> trim: aString matching: aCharacter [
	"Rust trim_matches(c)."
	| a |
	a := 1.
	[ a <= aString size and: [ (aString at: a) = aCharacter ] ] whileTrue: [ a := a + 1 ].
	^ self trimEnd: (aString allButFirst: a - 1) matching: aCharacter
]

{ #category : 'strings' }
StlTonel class >> before: aString than: otherString [
	"UTF-8 byte order (Rust String ordering)."
	| a b |
	a := aString utf8Encoded.
	b := otherString utf8Encoded.
	1 to: (a size min: b size) do: [ :i | (a at: i) = (b at: i) ifFalse: [ ^ (a at: i) < (b at: i) ] ].
	^ a size < b size
]

{ #category : 'strings' }
StlTonel class >> keyBefore: anArray than: otherArray [
	"Lexicographic order of tuples of strings."
	1 to: (anArray size min: otherArray size) do: [ :i |
		(anArray at: i) = (otherArray at: i) ifFalse: [ ^ self before: (anArray at: i) than: (otherArray at: i) ] ].
	^ anArray size < otherArray size
]

{ #category : 'strings' }
StlTonel class >> isIdent: aString [
	^ aString notEmpty and: [ aString allSatisfy: [ :c | c isAlphaNumeric or: [ c = $_ ] ] ]
]

{ #category : 'strings' }
StlTonel class >> sym: aString style: symbolStyle [
	symbolStyle ifFalse: [ ^ '''' , aString , '''' ].
	^ (self isIdent: aString)
		ifTrue: [ '#' , aString ]
		ifFalse: [ '#''' , aString , '''' ]
]

{ #category : 'strings' }
StlTonel class >> squash: aStringOrNil [
	"Every run of whitespace as one space: what the conflict check compares."
	aStringOrNil ifNil: [ ^ nil ].
	^ self join: (self words: aStringOrNil) with: ' '
]

{ #category : 'strings' }
StlTonel class >> normalise: aString [
	^ (self join: ((self linesOf: (self norm: aString)) collect: [ :l | l stlTrimRight ]) with: self lf) stlTrimRight
]

{ #category : 'json values' }
StlTonel class >> string: aDictionary at: aKey [
	"Rust as_str(): the value when it is a string, else nil."
	| v |
	v := aDictionary at: aKey ifAbsent: [ nil ].
	^ v isString ifTrue: [ v ] ifFalse: [ nil ]
]

{ #category : 'json values' }
StlTonel class >> strList: aDictionary at: aKey [
	| v |
	v := aDictionary at: aKey ifAbsent: [ nil ].
	(v isCollection and: [ v isString not and: [ v isDictionary not ] ]) ifFalse: [ ^ #() ].
	^ (v select: [ :e | e isString ]) asArray
]

{ #category : 'methods' }
StlTonel class >> selectorOfPattern: aPattern [
	| toks |
	toks := self words: aPattern.
	toks isEmpty ifTrue: [ ^ '' ].
	(toks first endsWith: ':') ifFalse: [ ^ toks first ].
	^ String streamContents: [ :s | 1 to: toks size by: 2 do: [ :i | s nextPutAll: (toks at: i) ] ]
]

{ #category : 'methods' }
StlTonel class >> parseHeader: aLine [
	"Answer {class header. pattern. tail} for 'Class >> pattern [ tail', or nil."
	| l i rest b |
	l := aLine stlTrimRight.
	i := l findString: ' >> '.
	i = 0 ifTrue: [ ^ nil ].
	rest := l allButFirst: i + 3.
	b := rest indexOf: $[.
	^ b = 0
		ifTrue: [ Array with: (l first: i - 1) with: rest stlTrim with: '' ]
		ifFalse: [ Array with: (l first: i - 1) with: (rest first: b - 1) stlTrim with: (rest allButFirst: b) stlTrim ]
]

{ #category : 'methods' }
StlTonel class >> canonicalSource: aPattern raw: aRaw [
	| rest |
	(aRaw beginsWith: aPattern) ifFalse: [ ^ aRaw ].
	rest := aRaw allButFirst: aPattern size.
	(rest isEmpty or: [ rest first = Character lf ]) ifTrue: [ ^ aRaw ].
	^ aPattern , self lf , (String with: Character tab) , rest stlTrim
]

{ #category : 'methods' }
StlTonel class >> methodSource: aHeader body: bodyLines [
	| pattern raw |
	pattern := self join: (self words: aHeader second) with: ' '.
	raw := String streamContents: [ :s |
		s nextPutAll: aHeader second.
		aHeader third isEmpty ifFalse: [ s space; nextPutAll: aHeader third ].
		bodyLines do: [ :l | s nextPut: Character lf; nextPutAll: l ] ].
	^ self canonicalSource: pattern raw: raw
]

{ #category : 'methods' }
StlTonel class >> inclusiveLinesOf: aString [
	"Rust split_inclusive(LF): {start. line with its LF}."
	| out start i |
	out := OrderedCollection new.
	start := 1.
	[ start <= aString size ] whileTrue: [
		i := aString indexOf: Character lf startingAt: start.
		i = 0 ifTrue: [ i := aString size ].
		out add: (Array with: start with: (aString copyFrom: start to: i)).
		start := i + 1 ].
	^ out
]

{ #category : 'methods' }
StlTonel class >> methodBlocks: aText [
	"Answer {start. stop+1. class header. selector} for every '{ #...' line followed by a method header.
	Scans by index (no copies of the lines): save calls this once per changed method."
	| n pos starts blocks |
	n := aText size.
	starts := OrderedCollection new.
	pos := 1.
	[ pos <= n ] whileTrue: [
		| eol |
		(pos + 2 <= n and: [ (aText at: pos) = ${ and: [ (aText at: pos + 1) = Character space and: [ (aText at: pos + 2) = $# ] ] ])
			ifTrue: [ starts add: pos ].
		eol := aText indexOf: Character lf startingAt: pos.
		pos := eol = 0 ifTrue: [ n + 1 ] ifFalse: [ eol + 1 ] ].
	blocks := OrderedCollection new.
	starts doWithIndex: [ :s :i |
		| end next lineEnd header |
		end := i < starts size ifTrue: [ starts at: i + 1 ] ifFalse: [ n + 1 ].
		next := (aText indexOf: Character lf startingAt: s) + 1.
		(next > 1 and: [ next <= n ]) ifTrue: [
			lineEnd := aText indexOf: Character lf startingAt: next.
			lineEnd = 0 ifTrue: [ lineEnd := n ].
			header := self parseHeader: (aText copyFrom: next to: lineEnd).
			header ifNotNil: [ blocks add: (Array with: s with: end with: header first with: (self selectorOfPattern: header second)) ] ] ].
	^ blocks
]

{ #category : 'methods' }
StlTonel class >> parseBlock: aBlock in: aText [
	"The normalised source of one method block, or nil when it is not a complete method (Rust's parse_methods skips it)."
	| lines header body |
	lines := self linesOf: (aText copyFrom: aBlock first to: aBlock second - 1).
	lines size >= 2 ifFalse: [ ^ nil ].
	header := (self parseHeader: (lines at: 2)) ifNil: [ ^ nil ].
	header := header copy.
	body := (lines allButFirst: 2) asOrderedCollection.
	[ body notEmpty and: [ body last stlTrim isEmpty ] ] whileTrue: [ body removeLast ].
	body isEmpty
		ifTrue: [
			"a method on one line: its closing bracket is the last ] of the header line"
			(header third endsWith: ']') ifFalse: [ ^ nil ].
			header at: 3 put: header third allButLast stlTrimRight ]
		ifFalse: [ body last stlTrim = ']' ifTrue: [ body removeLast ] ].
	^ self normalise: (self methodSource: header body: body)
]

{ #category : 'methods' }
StlTonel class >> parseMethods: aText [
	"Answer {class header. selector. normalised source} for every method of a Tonel text."
	| out |
	out := OrderedCollection new.
	(self methodBlocks: aText) do: [ :b |
		(self parseBlock: b in: aText) ifNotNil: [ :source | out add: (Array with: b third with: b fourth with: source) ] ].
	^ out
]

{ #category : 'methods' }
StlTonel class >> sourceOf: aHeader selector: aSelector blocks: blocks in: aText [
	"What parseMethods would find first for this method, parsing only the blocks of that name."
	blocks do: [ :b |
		(b third = aHeader and: [ b fourth = aSelector ]) ifTrue: [
			(self parseBlock: b in: aText) ifNotNil: [ :source | ^ source ] ] ].
	^ nil
]

{ #category : 'methods' }
StlTonel class >> renderMethod: aClassHeader protocol: aProtocol source: aSource style: symbolStyle [
	| lines pattern |
	lines := self linesOf: (self norm: aSource).
	pattern := lines isEmpty ifTrue: [ '' ] ifFalse: [ lines first stlTrimRight ].
	^ String streamContents: [ :s |
		s nextPutAll: '{ #category : '; nextPutAll: (self sym: aProtocol style: symbolStyle); nextPutAll: ' }'; nextPut: Character lf.
		s nextPutAll: aClassHeader; nextPutAll: ' >> '; nextPutAll: pattern; nextPutAll: ' ['; nextPut: Character lf.
		lines allButFirst do: [ :l | s nextPutAll: l; nextPut: Character lf ].
		s nextPut: $]; nextPut: Character lf ]
]

{ #category : 'methods' }
StlTonel class >> classSideHeader: aName trait: isTrait [
	^ isTrait ifTrue: [ aName , ' classSide' ] ifFalse: [ aName , ' class' ]
]

{ #category : 'methods' }
StlTonel class >> splitHeader: aHeader [
	"{class name. side}"
	(aHeader endsWith: ' classSide') ifTrue: [ ^ Array with: (aHeader allButLast: 10) with: 'class' ].
	(aHeader endsWith: ' class') ifTrue: [ ^ Array with: (aHeader allButLast: 6) with: 'class' ].
	^ Array with: aHeader with: 'instance'
]

{ #category : 'methods' }
StlTonel class >> conflictBase: base ours: ours theirs: theirs [
	"Three-way check of one method; nil when there is no conflict, else the problem."
	| b o t |
	b := self squash: base.
	o := self squash: ours.
	t := self squash: theirs.
	(t = b or: [ t = o ]) ifTrue: [ ^ nil ].
	(b isNil and: [ t notNil ]) ifTrue: [ ^ 'the file has a method of this name that the image did not know when it created its own' ].
	(b notNil and: [ t isNil ]) ifTrue: [ ^ 'the method was removed from the file after the image read it' ].
	^ 'the method in the file was changed after the image read it'
]

{ #category : 'classes' }
StlTonel class >> varList: aLabel items: names [
	names isEmpty ifTrue: [ ^ '' ].
	^ String streamContents: [ :s |
		s tab; nextPut: $#; nextPutAll: aLabel; nextPutAll: ' : ['; nextPut: Character lf.
		names do: [ :v | s tab; tab; nextPut: $'; nextPutAll: v; nextPut: $' ] separatedBy: [ s nextPut: $,; nextPut: Character lf ].
		s nextPut: Character lf; tab; nextPutAll: '],'; nextPut: Character lf ]
]

{ #category : 'classes' }
StlTonel class >> commentBlock: aComment [
	| text |
	text := self norm: aComment.
	text isEmpty ifTrue: [ ^ '' ].
	^ '"' , self lf , (text copyReplaceAll: '"' with: '""') , self lf , '"' , self lf
]

{ #category : 'classes' }
StlTonel class >> commentOfBlock: aBlock [
	| t |
	t := aBlock stlTrim.
	(t size < 2 or: [ t first ~= $" or: [ t last ~= $" ] ]) ifTrue: [ ^ '' ].
	^ (self norm: ((t copyFrom: 2 to: t size - 1) copyReplaceAll: '""' with: '"')) stlTrim
]

{ #category : 'classes' }
StlTonel class >> renderClass: aChange style: symbolStyle package: aPackage [
	| name isTrait |
	name := (self string: aChange at: 'class_name') ifNil: [ '' ].
	isTrait := (self string: aChange at: 'class_kind') = 'trait'.
	^ String streamContents: [ :s |
		(self string: aChange at: 'comment') ifNotNil: [ :c | s nextPutAll: (self commentBlock: c) ].
		isTrait
			ifTrue: [ s nextPutAll: 'Trait {'; lf; tab; nextPutAll: '#name : '; nextPutAll: (self sym: name style: symbolStyle); nextPut: $,; lf ]
			ifFalse: [
				s nextPutAll: 'Class {'; lf.
				s tab; nextPutAll: '#name : '; nextPutAll: (self sym: name style: symbolStyle); nextPut: $,; lf.
				s tab; nextPutAll: '#superclass : '; nextPutAll: (self sym: ((self string: aChange at: 'superclass') ifNil: [ 'Object' ]) style: symbolStyle); nextPut: $,; lf ].
		((self string: aChange at: 'traits') ifNil: [ '' ]) ifNotEmpty: [ :t | s tab; nextPutAll: '#traits : '''; nextPutAll: t; nextPutAll: ''','; lf ].
		((self string: aChange at: 'class_traits') ifNil: [ '' ]) ifNotEmpty: [ :t | s tab; nextPutAll: '#classTraits : '''; nextPutAll: t; nextPutAll: ''','; lf ].
		s nextPutAll: (self varList: 'instVars' items: (self strList: aChange at: 'instance_variables')).
		s nextPutAll: (self varList: 'classVars' items: (self strList: aChange at: 'class_variables')).
		s nextPutAll: (self varList: 'classInstVars' items: (self strList: aChange at: 'class_instance_variables')).
		symbolStyle
			ifTrue: [ s tab; nextPutAll: '#category : '; nextPutAll: (self sym: aPackage style: true); lf; nextPut: $}; lf ]
			ifFalse: [ s tab; nextPutAll: '#package : '''; nextPutAll: aPackage; nextPut: $'; lf; nextPut: $}; lf ] ]
]

{ #category : 'classes' }
StlTonel class >> listed: aBlock key: aKey [
	| marker i rest end |
	marker := '#' , aKey , ' : ['.
	i := aBlock findString: marker.
	i = 0 ifTrue: [ ^ #() ].
	rest := aBlock allButFirst: i + marker size - 1.
	end := rest indexOf: $].
	end = 0 ifTrue: [ end := rest size + 1 ].
	"Rust: split at quotes, keep every second piece (the quoted names)"
	^ Array streamContents: [ :s |
		((rest first: end - 1) splitOn: $') asArray doWithIndex: [ :each :n | n even ifTrue: [ s nextPut: each ] ] ]
]

{ #category : 'classes' }
StlTonel class >> listedNames: aBlock key: aKey [
	^ (self listed: aBlock key: aKey) collect: [ :v |
		| i |
		i := v findString: '=>'.
		(i = 0 ifTrue: [ v ] ifFalse: [ v first: i - 1 ]) stlTrim ]
]

{ #category : 'classes' }
StlTonel class >> commentEnd: aText [
	"Number of characters up to and including the leading comment block (0 when there is none)."
	| body i |
	body := aText stlTrimLeft.
	(body notEmpty and: [ body first = $" ]) ifFalse: [ ^ 0 ].
	i := 2.
	[ i <= body size ] whileTrue: [
		(body at: i) = $" ifTrue: [
			(i < body size and: [ (body at: i + 1) = $" ])
				ifTrue: [ i := i + 2 ]
				ifFalse: [ ^ aText size - body size + i ] ]
			ifFalse: [ i := i + 1 ] ].
	^ 0
]

{ #category : 'classes' }
StlTonel class >> definitionSpan: aText [
	"{start. stop+1} of the 'Class {' / 'Trait {' block, or nil."
	| from rest found start j |
	from := self commentEnd: aText.
	rest := aText allButFirst: from.
	found := (#('Class {' 'Trait {') collect: [ :m | rest findString: m ]) reject: [ :p | p = 0 ].
	found isEmpty ifTrue: [ ^ nil ].
	start := from + found min.
	j := aText findString: self lf , '}' startingAt: start.
	j = 0 ifTrue: [ ^ nil ].
	^ Array with: start with: j + 2
]

{ #category : 'classes' }
StlTonel class >> entryValue: aBlock key: aKey [
	| marker |
	marker := '#' , aKey , ' :'.
	(self linesOf: aBlock) do: [ :l |
		| t v |
		t := l stlTrimLeft.
		(t beginsWith: marker) ifTrue: [
			v := (self trimEnd: (t allButFirst: marker size) stlTrim matching: $,) stlTrim.
			(v beginsWith: '#') ifTrue: [ v := v allButFirst ].
			^ self trim: v matching: $' ] ].
	^ nil
]

{ #category : 'classes' }
StlTonel class >> composition: aString [
	^ self join: (self words: ((aString copyReplaceAll: '+' with: ' + ') copyReplaceAll: '-' with: ' - ')) with: ' '
]

{ #category : 'classes' }
StlTonel class >> defaultClassTraits: aTraits [
	^ self
		join: (((self composition: aTraits) splitOn: ' + ') asArray reject: [ :t | t isEmpty ] thenCollect: [ :t | t , ' classTrait' ])
		with: ' + '
]

{ #category : 'classes' }
StlTonel class >> definitionDifferences: aBlock with: aChange [
	"{field. image. files} per difference between a class definition of the image and the Tonel block."
	| out |
	out := OrderedCollection new.
	(self string: aChange at: 'superclass') ifNotNil: [ :image |
		(aBlock stlTrimLeft beginsWith: 'Trait') ifFalse: [
			| file |
			file := (self entryValue: aBlock key: 'superclass') ifNil: [ '' ].
			file = image ifFalse: [ out add: (Array with: 'superclass' with: image with: file) ] ] ].
	(aChange includesKey: 'traits') ifTrue: [
		| image file |
		image := self composition: ((self string: aChange at: 'traits') ifNil: [ '' ]).
		file := self composition: ((self entryValue: aBlock key: 'traits') ifNil: [ '' ]).
		file = image ifFalse: [ out add: (Array with: 'traits' with: image with: file) ].
		(aChange includesKey: 'class_traits') ifTrue: [
			| imageClass fileClass |
			imageClass := self composition: ((self string: aChange at: 'class_traits') ifNil: [ '' ]).
			fileClass := (self entryValue: aBlock key: 'classTraits')
				ifNil: [ self defaultClassTraits: image ]
				ifNotNil: [ :t | self composition: t ].
			fileClass = imageClass ifFalse: [ out add: (Array with: 'class_traits' with: imageClass with: fileClass) ] ] ].
	#( #('instance_variables' 'instVars') #('class_variables' 'classVars') #('class_instance_variables' 'classInstVars') )
		do: [ :pair |
			| v |
			v := aChange at: pair first ifAbsent: [ nil ].
			(v isCollection and: [ v isString not and: [ v isDictionary not ] ]) ifTrue: [
				| image file |
				image := self strList: aChange at: pair first.
				file := self listedNames: aBlock key: pair second.
				file asArray = image asArray ifFalse: [
					out add: (Array with: pair first with: (self join: image with: ' ') with: (self join: file with: ' ')) ] ] ].
	^ out
]

{ #category : 'classes' }
StlTonel class >> patchClassDefinition: aText with: aChange style: symbolStyle package: aPackage [
	"The text with its definition block (and comment) brought in line with the image's class, or nil when nothing differs."
	| span start end block wanted differences changed listsChanged traitsChanged varsChanged prefix commentChanged newPrefix
	  lines opener entries imageComment |
	span := self definitionSpan: aText.
	span ifNil: [ ^ nil ].
	start := span first.
	end := span second.
	block := aText copyFrom: start to: end - 1.
	wanted := Array
		with: 'instVars' -> (self strList: aChange at: 'instance_variables')
		with: 'classVars' -> (self strList: aChange at: 'class_variables')
		with: 'classInstVars' -> (self strList: aChange at: 'class_instance_variables').
	differences := self definitionDifferences: block with: aChange.
	changed := [ :field | differences anySatisfy: [ :d | d first = field ] ].
	listsChanged := (changed value: 'instance_variables') or: [ (changed value: 'class_variables') or: [ changed value: 'class_instance_variables' ] ].
	traitsChanged := (changed value: 'traits') or: [ changed value: 'class_traits' ].
	varsChanged := differences notEmpty.
	prefix := aText first: start - 1.
	imageComment := self string: aChange at: 'comment'.
	commentChanged := imageComment notNil and: [ (self norm: imageComment) stlTrim ~= (self commentOfBlock: prefix) ].
	(varsChanged or: [ commentChanged ]) ifFalse: [ ^ nil ].
	newPrefix := commentChanged ifTrue: [ self commentBlock: (imageComment ifNil: [ '' ]) ] ifFalse: [ prefix ].
	varsChanged ifFalse: [ ^ newPrefix , block , (aText allButFirst: end - 1) ].
	"entries: '#key : value', possibly over several lines (arrays)"
	lines := self linesOf: block.
	opener := lines isEmpty ifTrue: [ 'Class {' ] ifFalse: [ lines first ].
	entries := OrderedCollection new.
	(lines allButFirst) do: [ :l |
		| key t |
		l stlTrim = '}' ifTrue: [ ^ self finishPatch: newPrefix opener: opener entries: entries aText: aText end: end
			change: aChange wanted: wanted changed: changed listsChanged: listsChanged traitsChanged: traitsChanged style: symbolStyle package: aPackage ].
		t := l stlTrimLeft.
		key := ((t beginsWith: '#') and: [ (self words: t allButFirst) notEmpty ]) ifTrue: [ (self words: t allButFirst) first ] ifFalse: [ nil ].
		key
			ifNotNil: [ entries add: (Array with: key with: l) ]
			ifNil: [ entries ifNotEmpty: [ entries last at: 2 put: entries last second , self lf , l ] ] ].
	^ self finishPatch: newPrefix opener: opener entries: entries aText: aText end: end
		change: aChange wanted: wanted changed: changed listsChanged: listsChanged traitsChanged: traitsChanged style: symbolStyle package: aPackage
]

{ #category : 'classes' }
StlTonel class >> finishPatch: newPrefix opener: opener entries: entries aText: aText end: end change: aChange wanted: wanted changed: changed listsChanged: listsChanged traitsChanged: traitsChanged style: symbolStyle package: aPackage [
	| isList isTraitEntry lists traitEntries traitsAfter out inserted |
	isList := [ :k | listsChanged and: [ wanted anySatisfy: [ :w | w key = k ] ] ].
	isTraitEntry := [ :k | traitsChanged and: [ k = 'traits' or: [ k = 'classTraits' ] ] ].
	lists := [ listsChanged
		ifTrue: [ (wanted reject: [ :w | w value isEmpty ]) collect: [ :w |
			self trimEnd: (self trimEnd: (self varList: w key items: w value) matching: Character lf) matching: $, ] ]
		ifFalse: [ #() ] ].
	traitEntries := [
		| t |
		t := OrderedCollection new.
		traitsChanged ifTrue: [
			((self string: aChange at: 'traits') ifNil: [ '' ]) ifNotEmpty: [ :v | t add: (String with: Character tab) , '#traits : ''' , v , '''' ].
			((self string: aChange at: 'class_traits') ifNil: [ '' ]) ifNotEmpty: [ :v | t add: (String with: Character tab) , '#classTraits : ''' , v , '''' ] ].
		t ].
	traitsAfter := (entries anySatisfy: [ :e | e first = 'superclass' ]) ifTrue: [ 'superclass' ] ifFalse: [ 'name' ].
	out := OrderedCollection new.
	inserted := false.
	entries do: [ :e |
		| k raw |
		k := e first.
		raw := e second.
		((isList value: k) or: [ isTraitEntry value: k ]) ifFalse: [
			(inserted not and: [ k = 'category' or: [ k = 'package' ] ]) ifTrue: [
				out addAll: lists value.
				inserted := true ].
			(k = 'superclass' and: [ changed value: 'superclass' ])
				ifTrue: [ out add: (String with: Character tab) , '#superclass : ' , (self sym: ((self string: aChange at: 'superclass') ifNil: [ 'Object' ]) style: (raw includesSubstring: ': #')) ]
				ifFalse: [ out add: (self trimEnd: raw stlTrimRight matching: $,) ].
			k = traitsAfter ifTrue: [ out addAll: traitEntries value ] ] ].
	inserted ifFalse: [ out addAll: lists value ].
	(entries anySatisfy: [ :e | e first = 'package' or: [ e first = 'category' ] ]) ifFalse: [
		out add: (symbolStyle
			ifTrue: [ (String with: Character tab) , '#category : ' , (self sym: aPackage style: true) ]
			ifFalse: [ (String with: Character tab) , '#package : ''' , aPackage , '''' ]) ].
	^ newPrefix , opener , self lf , (self join: out with: ',' , self lf) , self lf , '}' , (aText allButFirst: end - 1)
]
