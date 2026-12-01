"
stlive find senders SELECTOR [--limit N]: senders of a selector (main.rs FindCmd).
"
Class {
	#name : 'StlCmdFindSenders',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdFindSenders class >> paths [
	^ #( 'find senders' )
]

{ #category : 'running' }
StlCmdFindSenders >> request [
	| limit m |
	limit := args integer: '--limit'.
	m := self dict.
	m at: 'selector' put: (args required: 'SELECTOR').
	args done.
	self put: 'limit' value: limit in: m.
	^ 'find.senders' -> m
]
