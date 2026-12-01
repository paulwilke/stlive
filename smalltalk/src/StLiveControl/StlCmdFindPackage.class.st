"
stlive find package PATTERN [--limit N]: packages by name (main.rs FindCmd).
"
Class {
	#name : 'StlCmdFindPackage',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdFindPackage class >> paths [
	^ #( 'find package' )
]

{ #category : 'running' }
StlCmdFindPackage >> request [
	| limit m |
	limit := args integer: '--limit'.
	m := self dict.
	m at: 'pattern' put: (args required: 'PATTERN').
	args done.
	self put: 'limit' value: limit in: m.
	^ 'find.package' -> m
]
