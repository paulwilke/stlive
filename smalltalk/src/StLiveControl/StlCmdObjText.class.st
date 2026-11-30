"
stlive obj text REF [--offset N] [--limit N]: full text of a string (or printString of any object), paginated by
characters (main.rs ObjCmd::Text).
"
Class {
	#name : 'StlCmdObjText',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdObjText class >> paths [
	^ #( 'obj text' )
]

{ #category : 'running' }
StlCmdObjText >> request [
	| offset limit m |
	offset := args integer: '--offset'.
	limit := args integer: '--limit'.
	m := self dict.
	m at: 'ref' put: (args required: 'REF').
	args done.
	self put: 'offset' value: offset in: m.
	self put: 'limit' value: limit in: m.
	^ 'obj.text' -> m
]
