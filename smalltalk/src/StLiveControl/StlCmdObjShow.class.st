"
stlive obj show REF [--offset N] [--limit N] [--raw]: summary of an object with its instance variables, paginated
(main.rs ObjCmd::Show).
"
Class {
	#name : 'StlCmdObjShow',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdObjShow class >> paths [
	^ #( 'obj show' )
]

{ #category : 'running' }
StlCmdObjShow >> request [
	| offset limit raw m |
	offset := args integer: '--offset'.
	limit := args integer: '--limit'.
	raw := args flag: '--raw'.
	m := self dict.
	m at: 'ref' put: (args required: 'REF').
	args done.
	self put: 'offset' value: offset in: m.
	self put: 'limit' value: limit in: m.
	raw ifTrue: [ m at: 'raw' put: true ].
	^ 'obj.show' -> m
]
