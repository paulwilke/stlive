"
stlive find implementors SELECTOR [--limit N]: implementors of a selector (main.rs FindCmd).
"
Class {
	#name : 'StlCmdFindImplementors',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdFindImplementors class >> paths [
	^ #( 'find implementors' )
]

{ #category : 'running' }
StlCmdFindImplementors >> request [
	| limit m |
	limit := args integer: '--limit'.
	m := self dict.
	m at: 'selector' put: (args required: 'SELECTOR').
	args done.
	self put: 'limit' value: limit in: m.
	^ 'find.implementors' -> m
]
