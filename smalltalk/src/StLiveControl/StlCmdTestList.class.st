"
stlive test list [PATTERN] [--limit N]: test classes by class or package name (main.rs TestCmd::List).
"
Class {
	#name : 'StlCmdTestList',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdTestList class >> paths [
	^ #( 'test list' )
]

{ #category : 'running' }
StlCmdTestList >> request [
	| limit m |
	limit := args integer: '--limit'.
	m := self dict.
	self put: 'pattern' value: args next in: m.
	args done.
	self put: 'limit' value: limit in: m.
	^ 'test.list' -> m
]
