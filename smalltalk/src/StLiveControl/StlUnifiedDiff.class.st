"
A unified diff of two texts, byte for byte what the Rust crate similar 2.7.0 writes for
	TextDiff::from_lines(old, new).unified_diff().context_radius(n).header(a, b).to_string()
(stlive's main::add_diff uses radius 2 and the header before/after).

The steps are similar's, ported one by one:
	tokenizeLines:      text::DiffableStr::tokenize_lines (a line keeps its CRLF, LF or lone CR)
	myers / conquer     algorithms::myers (divide and conquer over the middle snake, common prefix and suffix first;
	                    from_lines sets no deadline)
	cleanUp             algorithms::compact::cleanup_diff_ops (slides deletes and inserts up and down)
	replaceOps:         algorithms::Replace (a delete followed by inserts becomes a replace)
	groupOps            common::group_diff_ops (hunks with `contextRadius` lines of context)
	writeOn:            udiff::UnifiedDiff's Display (hunk headers, the missing newline marker)
Lines are compared through integer ids, as similar's IdentifyDistinct does for more than 100 lines: same lines,
same id, so the result does not change.

Ported from similar 2.7.0, (c) Armin Ronacher and contributors, Apache License 2.0; modified. See
THIRD-PARTY-NOTICES.
"
Class {
	#name : 'StlUnifiedDiff',
	#superclass : 'Object',
	#instVars : [
		'oldLines',
		'newLines',
		'oldIds',
		'newIds',
		'vf',
		'vb',
		'ops',
		'contextRadius',
		'header',
		'lastYieldMs'
	],
	#package : 'StLiveControl'
}

{ #category : 'instance creation' }
StlUnifiedDiff class >> old: oldText new: newText [
	^ self new setOld: oldText new: newText
]

{ #category : 'convenience' }
StlUnifiedDiff class >> stliveDiffOld: oldText new: newText [
	"main::add_diff: context radius 2, header before/after."
	^ (self old: oldText new: newText)
		contextRadius: 2;
		header: 'before' -> 'after';
		string
]

{ #category : 'tokenizing' }
StlUnifiedDiff class >> tokenizeLines: aString [
	"DiffableStr::tokenize_lines: every line with its terminator (CRLF, LF or a lone CR); a last line without one."
	| lines last i |
	lines := OrderedCollection new.
	last := 1.
	i := 1.
	[ i <= aString size ] whileTrue: [
		| c |
		c := aString at: i.
		c = Character cr
			ifTrue: [
				(i < aString size and: [ (aString at: i + 1) = Character lf ])
					ifTrue: [
						lines add: (aString copyFrom: last to: i + 1).
						i := i + 1 ]
					ifFalse: [ lines add: (aString copyFrom: last to: i) ].
				last := i + 1 ]
			ifFalse: [
				c = Character lf ifTrue: [
					lines add: (aString copyFrom: last to: i).
					last := i + 1 ] ].
		i := i + 1 ].
	last <= aString size ifTrue: [ lines add: (aString copyFrom: last to: aString size) ].
	^ lines asArray
]

{ #category : 'initialization' }
StlUnifiedDiff >> setOld: oldText new: newText [
	oldLines := self class tokenizeLines: oldText.
	newLines := self class tokenizeLines: newText.
	contextRadius := 3.
	header := nil.
	self identifyLines
]

{ #category : 'initialization' }
StlUnifiedDiff >> identifyLines [
	"One integer per distinct line, shared by both texts. Keys are code point arrays: a ByteString and a WideString
	with the same characters are the same line."
	| ids idOf |
	ids := Dictionary new.
	idOf := [ :line | ids at: (line asArray collect: [ :c | c asInteger ]) ifAbsentPut: [ ids size + 1 ] ].
	oldIds := oldLines collect: idOf.
	newIds := newLines collect: idOf
]

{ #category : 'accessing' }
StlUnifiedDiff >> contextRadius: anInteger [
	contextRadius := anInteger
]

{ #category : 'accessing' }
StlUnifiedDiff >> header: anAssociation [
	"oldName -> newName, written as --- and +++ lines before the first hunk."
	header := anAssociation
]

{ #category : 'accessing' }
StlUnifiedDiff >> ops [
	"similar::TextDiff::ops (captured through Compact and Replace)."
	ops ifNil: [ self computeOps ].
	^ ops
]

{ #category : 'diffing' }
StlUnifiedDiff >> computeOps [
	| maxD |
	ops := OrderedCollection new.
	lastYieldMs := Time millisecondClockValue.
	maxD := self maxDFor: oldIds size and: newIds size.
	vf := self newV: maxD.
	vb := self newV: maxD.
	self conquerOld: 0 to: oldIds size new: 0 to: newIds size.
	self cleanUp.
	ops := self replaceOps: ops
]

{ #category : 'myers' }
StlUnifiedDiff >> maxDFor: n and: m [
	^ (n + m + 1) // 2 + 1
]

{ #category : 'myers' }
StlUnifiedDiff >> newV: maxD [
	"myers::V: 2 * maxD slots indexed from -maxD (stored with the offset in slot 1)."
	^ Array new: 2 * maxD + 1 withAll: 0
]

{ #category : 'myers' }
StlUnifiedDiff >> v: anArray at: k [
	^ anArray at: k + (anArray size // 2) + 1
]

{ #category : 'myers' }
StlUnifiedDiff >> v: anArray at: k put: x [
	^ anArray at: k + (anArray size // 2) + 1 put: x
]

{ #category : 'myers' }
StlUnifiedDiff >> prefixOld: oldStart to: oldEnd new: newStart to: newEnd [
	"utils::common_prefix_len over half-open, 0-based ranges."
	| n |
	(oldStart >= oldEnd or: [ newStart >= newEnd ]) ifTrue: [ ^ 0 ].
	n := 0.
	[ oldStart + n < oldEnd and: [ newStart + n < newEnd and: [ (newIds at: newStart + n + 1) = (oldIds at: oldStart + n + 1) ] ] ]
		whileTrue: [ n := n + 1 ].
	^ n
]

{ #category : 'myers' }
StlUnifiedDiff >> suffixOld: oldStart to: oldEnd new: newStart to: newEnd [
	"utils::common_suffix_len over half-open, 0-based ranges."
	| n |
	(oldStart >= oldEnd or: [ newStart >= newEnd ]) ifTrue: [ ^ 0 ].
	n := 0.
	[ oldEnd - n > oldStart and: [ newEnd - n > newStart and: [ (newIds at: newEnd - n) = (oldIds at: oldEnd - n) ] ] ]
		whileTrue: [ n := n + 1 ].
	^ n
]

{ #category : 'myers' }
StlUnifiedDiff >> conquerOld: oldStart0 to: oldEnd0 new: newStart0 to: newEnd0 [
	"myers::conquer."
	| oldStart oldEnd newStart newEnd prefix suffix suffixOld suffixNew |
	oldStart := oldStart0. oldEnd := oldEnd0. newStart := newStart0. newEnd := newEnd0.
	prefix := self prefixOld: oldStart to: oldEnd new: newStart to: newEnd.
	prefix > 0 ifTrue: [ self hookEqualOld: oldStart new: newStart len: prefix ].
	oldStart := oldStart + prefix.
	newStart := newStart + prefix.
	suffix := self suffixOld: oldStart to: oldEnd new: newStart to: newEnd.
	suffixOld := oldEnd - suffix.
	suffixNew := newEnd - suffix.
	oldEnd := oldEnd - suffix.
	newEnd := newEnd - suffix.
	(oldStart >= oldEnd and: [ newStart >= newEnd ]) ifFalse: [
		newStart >= newEnd
			ifTrue: [ self hookDeleteOld: oldStart len: oldEnd - oldStart new: newStart ]
			ifFalse: [
				oldStart >= oldEnd
					ifTrue: [ self hookInsertOld: oldStart new: newStart len: newEnd - newStart ]
					ifFalse: [
						(self middleSnakeOld: oldStart to: oldEnd new: newStart to: newEnd)
							ifNil: [
								self hookDeleteOld: oldStart len: oldEnd - oldStart new: newStart.
								self hookInsertOld: oldStart new: newStart len: newEnd - newStart ]
							ifNotNil: [ :snake |
								self conquerOld: oldStart to: snake first new: newStart to: snake second.
								self conquerOld: snake first to: oldEnd new: snake second to: newEnd ] ] ] ].
	suffix > 0 ifTrue: [ self hookEqualOld: suffixOld new: suffixNew len: suffix ]
]

{ #category : 'myers' }
StlUnifiedDiff >> middleSnakeOld: oldStart to: oldEnd new: newStart to: newEnd [
	"myers::find_middle_snake: {x. y} (absolute indexes) or nil. Without a deadline it always finds one."
	| n m delta odd dMax |
	n := oldEnd - oldStart.
	m := newEnd - newStart.
	delta := n - m.
	odd := delta odd.
	self v: vf at: 1 put: 0.
	self v: vb at: 1 put: 0.
	dMax := self maxDFor: n and: m.
	0 to: dMax - 1 do: [ :d |
		self yieldNow.
		d to: d negated by: -2 do: [ :k |
			| x y x0 y0 |
			x := (k = d negated or: [ k ~= d and: [ (self v: vf at: k - 1) < (self v: vf at: k + 1) ] ])
				ifTrue: [ self v: vf at: k + 1 ]
				ifFalse: [ (self v: vf at: k - 1) + 1 ].
			y := x - k.
			x0 := x.
			y0 := y.
			(x < n and: [ y >= 0 and: [ y < m ] ]) ifTrue: [
				x := x + (self prefixOld: oldStart + x to: oldEnd new: newStart + y to: newEnd) ].
			self v: vf at: k put: x.
			(odd and: [ (k - delta) abs <= (d - 1) ]) ifTrue: [
				(self v: vf at: k) + (self v: vb at: (k - delta) negated) >= n ifTrue: [
					^ { x0 + oldStart. y0 + newStart } ] ] ].
		d to: d negated by: -2 do: [ :k |
			| x y |
			x := (k = d negated or: [ k ~= d and: [ (self v: vb at: k - 1) < (self v: vb at: k + 1) ] ])
				ifTrue: [ self v: vb at: k + 1 ]
				ifFalse: [ (self v: vb at: k - 1) + 1 ].
			y := x - k.
			(x < n and: [ y >= 0 and: [ y < m ] ]) ifTrue: [
				| advance |
				advance := self suffixOld: oldStart to: oldStart + n - x new: newStart to: newStart + m - y.
				x := x + advance.
				y := y + advance ].
			self v: vb at: k put: x.
			(odd not and: [ (k - delta) abs <= d ]) ifTrue: [
				(self v: vb at: k) + (self v: vf at: (k - delta) negated) >= n ifTrue: [
					^ { n - x + oldStart. m - y + newStart } ] ] ] ].
	^ nil
]

{ #category : 'myers' }
StlUnifiedDiff >> yieldNow [
	"A long diff must not starve the control image's other processes (the acceptor, other connections)."
	Time millisecondClockValue - lastYieldMs > 20 ifTrue: [
		(Delay forMilliseconds: 1) wait.
		lastYieldMs := Time millisecondClockValue ]
]

{ #category : 'hook' }
StlUnifiedDiff >> hookEqualOld: o new: n len: len [
	ops add: (StlDiffOp equalOld: o new: n len: len)
]

{ #category : 'hook' }
StlUnifiedDiff >> hookDeleteOld: o len: len new: n [
	ops add: (StlDiffOp deleteOld: o len: len new: n)
]

{ #category : 'hook' }
StlUnifiedDiff >> hookInsertOld: o new: n len: len [
	ops add: (StlDiffOp insertOld: o new: n len: len)
]

{ #category : 'compact' }
StlUnifiedDiff >> cleanUp [
	"compact::cleanup_diff_ops: first every delete, then every insert is shifted up and down."
	#( #delete #insert ) do: [ :which |
		| pointer |
		pointer := 1.
		[ pointer <= ops size ] whileTrue: [
			(ops at: pointer) tag = which ifTrue: [
				pointer := self shiftUp: pointer.
				pointer := self shiftDown: pointer ].
			pointer := pointer + 1 ] ]
]

{ #category : 'compact' }
StlUnifiedDiff >> shiftUp: start [
	"compact::shift_diff_ops_up (pointer 1-based here)."
	| pointer |
	pointer := start.
	[ pointer > 1 ] whileTrue: [
		| prev this tags |
		prev := (ops at: pointer - 1) copy.
		this := (ops at: pointer) copy.
		tags := { this tag. prev tag }.
		(tags = #( #insert #equal ) or: [ tags = #( #delete #equal ) ])
			ifTrue: [
				| suffix |
				suffix := self suffixOld: prev oldStart to: prev oldEnd new: this newStart to: this newEnd.
				suffix > 0
					ifTrue: [
						(pointer < ops size and: [ (ops at: pointer + 1) tag = #equal ])
							ifTrue: [ (ops at: pointer + 1) growLeft: suffix ]
							ifFalse: [
								ops add: (StlDiffOp
										equalOld: prev oldEnd - suffix
										new: this newEnd - suffix
										len: (this tag = #insert ifTrue: [ suffix ] ifFalse: [ prev oldLen - suffix ]))
									afterIndex: pointer ].
						(ops at: pointer) shiftLeft: suffix.
						(ops at: pointer - 1) shrinkLeft: suffix.
						(ops at: pointer - 1) isEmpty ifTrue: [
							ops removeAt: pointer - 1.
							pointer := pointer - 1 ] ]
					ifFalse: [
						(ops at: pointer - 1) isEmpty ifFalse: [ ^ pointer ].
						ops removeAt: pointer - 1.
						pointer := pointer - 1 ] ]
			ifFalse: [
				(tags = #( #insert #delete ) or: [ tags = #( #delete #insert ) ])
					ifTrue: [
						ops swap: pointer - 1 with: pointer.
						pointer := pointer - 1 ]
					ifFalse: [
						tags = #( #insert #insert )
							ifTrue: [ (ops at: pointer - 1) growRight: this newLen ]
							ifFalse: [
								tags = #( #delete #delete ) ifFalse: [ self error: 'unexpected tag' ].
								(ops at: pointer - 1) growRight: this oldLen ].
						ops removeAt: pointer.
						pointer := pointer - 1 ] ] ].
	^ pointer
]

{ #category : 'compact' }
StlUnifiedDiff >> shiftDown: start [
	"compact::shift_diff_ops_down (pointer 1-based here)."
	| pointer |
	pointer := start.
	[ pointer < ops size ] whileTrue: [
		| next this tags |
		next := (ops at: pointer + 1) copy.
		this := (ops at: pointer) copy.
		tags := { this tag. next tag }.
		(tags = #( #insert #equal ) or: [ tags = #( #delete #equal ) ])
			ifTrue: [
				| prefix |
				prefix := self prefixOld: next oldStart to: next oldEnd new: this newStart to: this newEnd.
				prefix > 0
					ifTrue: [
						(pointer > 1 and: [ (ops at: pointer - 1) tag = #equal ])
							ifTrue: [ (ops at: pointer - 1) growRight: prefix ]
							ifFalse: [
								ops add: (StlDiffOp equalOld: next oldStart new: this newStart len: prefix) beforeIndex: pointer.
								pointer := pointer + 1 ].
						(ops at: pointer) shiftRight: prefix.
						(ops at: pointer + 1) shrinkRight: prefix.
						(ops at: pointer + 1) isEmpty ifTrue: [ ops removeAt: pointer + 1 ] ]
					ifFalse: [
						(ops at: pointer + 1) isEmpty ifFalse: [ ^ pointer ].
						ops removeAt: pointer + 1 ] ]
			ifFalse: [
				(tags = #( #insert #delete ) or: [ tags = #( #delete #insert ) ])
					ifTrue: [
						ops swap: pointer with: pointer + 1.
						pointer := pointer + 1 ]
					ifFalse: [
						tags = #( #insert #insert )
							ifTrue: [ (ops at: pointer) growRight: next newLen ]
							ifFalse: [
								tags = #( #delete #delete ) ifFalse: [ self error: 'unexpected tag' ].
								(ops at: pointer) growRight: next oldLen ].
						ops removeAt: pointer + 1 ] ] ].
	^ pointer
]

{ #category : 'replace' }
StlUnifiedDiff >> replaceOps: someOps [
	"algorithms::Replace in front of Capture: runs of equal ops merge, a delete run followed by an insert run becomes
	one replace."
	| out del ins eq flushEq flushDelIns |
	out := OrderedCollection new.
	del := ins := eq := nil.
	flushEq := [
		eq ifNotNil: [ out add: (StlDiffOp equalOld: eq first new: eq second len: eq third) ].
		eq := nil ].
	flushDelIns := [
		del
			ifNotNil: [
				ins
					ifNotNil: [ out add: (StlDiffOp replaceOld: del first len: del second new: ins second len: ins third) ]
					ifNil: [ out add: (StlDiffOp deleteOld: del first len: del second new: del third) ] ]
			ifNil: [ ins ifNotNil: [ out add: (StlDiffOp insertOld: ins first new: ins second len: ins third) ] ].
		del := ins := nil ].
	someOps do: [ :op |
		op tag = #equal ifTrue: [
			flushDelIns value.
			eq := eq
				ifNil: [ { op oldStart. op newStart. op oldLen } ]
				ifNotNil: [ { eq first. eq second. eq third + op oldLen } ] ].
		op tag = #delete ifTrue: [
			flushEq value.
			del := del
				ifNil: [ { op oldStart. op oldLen. op newStart } ]
				ifNotNil: [ { del first. del second + op oldLen. del third } ] ].
		op tag = #insert ifTrue: [
			flushEq value.
			ins := ins
				ifNil: [ { op oldStart. op newStart. op newLen } ]
				ifNotNil: [ { ins first. ins second. ins third + op newLen } ] ] ].
	flushEq value.
	flushDelIns value.
	^ out
]

{ #category : 'grouping' }
StlUnifiedDiff >> groupOps [
	"common::group_diff_ops: hunks of ops, with at most contextRadius equal lines around the changes."
	| all n pending groups |
	all := self ops collect: [ :op | op copy ].
	all isEmpty ifTrue: [ ^ #() ].
	n := contextRadius.
	pending := OrderedCollection new.
	groups := OrderedCollection new.
	all first tag = #equal ifTrue: [
		| op offset |
		op := all first.
		offset := (op oldLen - n) max: 0.
		op adjustOffset: offset len: offset negated ].
	all last tag = #equal ifTrue: [
		| op |
		op := all last.
		op adjustOffset: 0 len: ((op oldLen - n) max: 0) negated ].
	all do: [ :op |
		(op tag = #equal and: [ op oldLen > (n * 2) ])
			ifTrue: [
				| offset |
				pending add: (StlDiffOp equalOld: op oldStart new: op newStart len: n).
				groups add: pending.
				offset := (op oldLen - n) max: 0.
				pending := OrderedCollection with: (StlDiffOp equalOld: op oldStart + offset new: op newStart + offset len: op oldLen - offset) ]
			ifFalse: [ pending add: op ] ].
	(pending isEmpty or: [ pending size = 1 and: [ pending first tag = #equal ] ]) ifFalse: [ groups add: pending ].
	^ groups
]

{ #category : 'writing' }
StlUnifiedDiff >> string [
	^ String streamContents: [ :s | self writeOn: s ]
]

{ #category : 'writing' }
StlUnifiedDiff >> writeOn: aStream [
	"UnifiedDiff's Display: the header before the first hunk only; nothing at all without hunks."
	| first |
	first := true.
	(self groupOps reject: [ :g | g isEmpty ]) do: [ :hunk |
		(first and: [ header notNil ]) ifTrue: [
			aStream nextPutAll: '--- '; nextPutAll: header key; lf.
			aStream nextPutAll: '+++ '; nextPutAll: header value; lf ].
		first := false.
		self writeHunk: hunk on: aStream ]
]

{ #category : 'writing' }
StlUnifiedDiff >> writeHunk: someOps on: aStream [
	"UnifiedDiffHunk's Display: the @@ line, then every change; a line without a terminator gets the marker."
	aStream
		nextPutAll: '@@ -';
		nextPutAll: (self rangeFrom: someOps first oldStart to: someOps last oldEnd);
		nextPutAll: ' +';
		nextPutAll: (self rangeFrom: someOps first newStart to: someOps last newEnd);
		nextPutAll: ' @@';
		lf.
	someOps do: [ :op |
		(op tag = #equal) ifTrue: [
			op oldStart + 1 to: op oldEnd do: [ :i | self writeChange: Character space line: (oldLines at: i) on: aStream ] ].
		(op tag = #delete or: [ op tag = #replace ]) ifTrue: [
			op oldStart + 1 to: op oldEnd do: [ :i | self writeChange: $- line: (oldLines at: i) on: aStream ] ].
		(op tag = #insert or: [ op tag = #replace ]) ifTrue: [
			op newStart + 1 to: op newEnd do: [ :i | self writeChange: $+ line: (newLines at: i) on: aStream ] ] ]
]

{ #category : 'writing' }
StlUnifiedDiff >> writeChange: aCharacter line: aLine on: aStream [
	aStream nextPut: aCharacter; nextPutAll: aLine.
	(aLine notEmpty and: [ aLine last = Character lf or: [ aLine last = Character cr ] ]) ifFalse: [
		aStream lf; nextPutAll: '\ No newline at end of file'; lf ]
]

{ #category : 'writing' }
StlUnifiedDiff >> rangeFrom: start to: end [
	"UnifiedDiffHunkRange's Display: 'start' for one line, else 'start,len' (start one lower for an empty range)."
	| beginning len |
	beginning := start + 1.
	len := (end - start) max: 0.
	len = 1 ifTrue: [ ^ beginning printString ].
	len = 0 ifTrue: [ beginning := beginning - 1 ].
	^ beginning printString , ',' , len printString
]
