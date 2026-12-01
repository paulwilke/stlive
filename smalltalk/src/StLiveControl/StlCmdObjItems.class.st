"
stlive obj items REF [--offset N] [--limit N]: elements of a collection, paginated (main.rs ObjCmd::Items).
"
Class {
	#name : 'StlCmdObjItems',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdObjItems class >> paths [
	^ #( 'obj items' )
]

{ #category : 'running' }
StlCmdObjItems >> request [
	| offset limit m |
	offset := args integer: '--offset'.
	limit := args integer: '--limit'.
	m := self dict.
	m at: 'ref' put: (args required: 'REF').
	args done.
	self put: 'offset' value: offset in: m.
	self put: 'limit' value: limit in: m.
	^ 'obj.items' -> m
]
