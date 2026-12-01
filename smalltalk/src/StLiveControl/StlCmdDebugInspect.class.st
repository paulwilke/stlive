"
stlive debug inspect SESSION: compact description of a session (main.rs DebugCmd::Inspect).
"
Class {
	#name : 'StlCmdDebugInspect',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdDebugInspect class >> paths [
	^ #( 'debug inspect' )
]

{ #category : 'running' }
StlCmdDebugInspect >> request [
	| m |
	m := self dict.
	m at: 'session' put: (args required: 'SESSION').
	args done.
	^ 'debug.inspect' -> m
]
