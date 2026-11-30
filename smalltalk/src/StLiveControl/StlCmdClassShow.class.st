"
stlive class show NAME [--offset N] [--limit N]: hierarchy, variables and methods of 'Foo' or 'Foo class'
(main.rs ClassCmd::Show).
"
Class {
	#name : 'StlCmdClassShow',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdClassShow class >> paths [
	^ #( 'class show' )
]

{ #category : 'running' }
StlCmdClassShow >> request [
	| offset limit m |
	offset := args integer: '--offset'.
	limit := args integer: '--limit'.
	m := self dict.
	m at: 'name' put: (args required: 'NAME').
	args done.
	self put: 'offset' value: offset in: m.
	self put: 'limit' value: limit in: m.
	^ 'class.show' -> m
]
