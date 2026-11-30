"
stlive find class PATTERN [--limit N]: classes by name (main.rs FindCmd).
"
Class {
	#name : 'StlCmdFindClass',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdFindClass class >> paths [
	^ #( 'find class' )
]

{ #category : 'running' }
StlCmdFindClass >> request [
	| limit m |
	limit := args integer: '--limit'.
	m := self dict.
	m at: 'pattern' put: (args required: 'PATTERN').
	args done.
	self put: 'limit' value: limit in: m.
	^ 'find.class' -> m
]
