"
stlive debug list [--all]: debug sessions (main.rs DebugCmd::List); 'all' is always sent.
"
Class {
	#name : 'StlCmdDebugList',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdDebugList class >> paths [
	^ #( 'debug list' )
]

{ #category : 'running' }
StlCmdDebugList >> request [
	| all m |
	all := args flag: '--all'.
	args done.
	m := self dict.
	m at: 'all' put: all.
	^ 'debug.list' -> m
]
