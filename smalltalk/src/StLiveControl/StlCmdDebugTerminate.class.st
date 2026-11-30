"
stlive debug terminate [SESSION] [--all]: terminate a session or all of them (main.rs DebugCmd::Terminate).
"
Class {
	#name : 'StlCmdDebugTerminate',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdDebugTerminate class >> paths [
	^ #( 'debug terminate' )
]

{ #category : 'running' }
StlCmdDebugTerminate >> request [
	| all m |
	all := args flag: '--all'.
	m := self dict.
	self put: 'session' value: args next in: m.
	args done.
	all ifTrue: [ m at: 'all' put: true ].
	^ 'debug.terminate' -> m
]
