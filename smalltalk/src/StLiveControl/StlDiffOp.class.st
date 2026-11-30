"
One operation of a diff (similar::DiffOp): equal, delete, insert or replace, over 0-based line indexes of the old
and the new text. One shape for all four tags: an equal op has oldLen = newLen, a delete has newLen = 0, an insert
oldLen = 0. The adjusting messages (shiftLeft:, growRight:, ...) are DiffOp's crate-private ones used by
similar's Compact hook.

Ported from similar 2.7.0, (c) Armin Ronacher and contributors, Apache License 2.0; modified. See
THIRD-PARTY-NOTICES.
"
Class {
	#name : 'StlDiffOp',
	#superclass : 'Object',
	#instVars : [
		'tag',
		'oldIndex',
		'oldLen',
		'newIndex',
		'newLen'
	],
	#package : 'StLiveControl'
}

{ #category : 'instance creation' }
StlDiffOp class >> tag: aSymbol oldIndex: o oldLen: ol newIndex: n newLen: nl [
	^ self new setTag: aSymbol oldIndex: o oldLen: ol newIndex: n newLen: nl
]

{ #category : 'instance creation' }
StlDiffOp class >> equalOld: o new: n len: len [
	^ self tag: #equal oldIndex: o oldLen: len newIndex: n newLen: len
]

{ #category : 'instance creation' }
StlDiffOp class >> deleteOld: o len: len new: n [
	^ self tag: #delete oldIndex: o oldLen: len newIndex: n newLen: 0
]

{ #category : 'instance creation' }
StlDiffOp class >> insertOld: o new: n len: len [
	^ self tag: #insert oldIndex: o oldLen: 0 newIndex: n newLen: len
]

{ #category : 'instance creation' }
StlDiffOp class >> replaceOld: o len: ol new: n len: nl [
	^ self tag: #replace oldIndex: o oldLen: ol newIndex: n newLen: nl
]

{ #category : 'initialization' }
StlDiffOp >> setTag: aSymbol oldIndex: o oldLen: ol newIndex: n newLen: nl [
	tag := aSymbol.
	oldIndex := o.
	oldLen := ol.
	newIndex := n.
	newLen := nl
]

{ #category : 'accessing' }
StlDiffOp >> tag [
	^ tag
]

{ #category : 'accessing' }
StlDiffOp >> oldStart [
	^ oldIndex
]

{ #category : 'accessing' }
StlDiffOp >> oldEnd [
	^ oldIndex + oldLen
]

{ #category : 'accessing' }
StlDiffOp >> oldLen [
	^ oldLen
]

{ #category : 'accessing' }
StlDiffOp >> newStart [
	^ newIndex
]

{ #category : 'accessing' }
StlDiffOp >> newEnd [
	^ newIndex + newLen
]

{ #category : 'accessing' }
StlDiffOp >> newLen [
	^ newLen
]

{ #category : 'testing' }
StlDiffOp >> isEmpty [
	^ oldLen <= 0 and: [ newLen <= 0 ]
]

{ #category : 'adjusting' }
StlDiffOp >> adjustOffset: offsetDelta len: lenDelta [
	"DiffOp::adjust: both indexes move by offsetDelta; the lengths the tag has change by lenDelta."
	oldIndex := oldIndex + offsetDelta.
	newIndex := newIndex + offsetDelta.
	(tag = #equal or: [ tag = #delete or: [ tag = #replace ] ]) ifTrue: [ oldLen := oldLen + lenDelta ].
	(tag = #equal or: [ tag = #insert or: [ tag = #replace ] ]) ifTrue: [ newLen := newLen + lenDelta ]
]

{ #category : 'adjusting' }
StlDiffOp >> shiftLeft: n [
	self adjustOffset: n negated len: 0
]

{ #category : 'adjusting' }
StlDiffOp >> shiftRight: n [
	self adjustOffset: n len: 0
]

{ #category : 'adjusting' }
StlDiffOp >> growLeft: n [
	self adjustOffset: n negated len: n
]

{ #category : 'adjusting' }
StlDiffOp >> growRight: n [
	self adjustOffset: 0 len: n
]

{ #category : 'adjusting' }
StlDiffOp >> shrinkLeft: n [
	self adjustOffset: 0 len: n negated
]

{ #category : 'adjusting' }
StlDiffOp >> shrinkRight: n [
	self adjustOffset: n len: n negated
]

{ #category : 'printing' }
StlDiffOp >> printOn: aStream [
	aStream nextPutAll: tag; space; print: oldIndex; nextPut: $+; print: oldLen; space; print: newIndex; nextPut: $+; print: newLen
]
