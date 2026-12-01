"
stlive debug rerun SESSION: re-run the original operation with the current code (main.rs DebugCmd::Rerun).
"
Class {
	#name : 'StlCmdDebugRerun',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdDebugRerun class >> paths [
	^ #( 'debug rerun' )
]

{ #category : 'running' }
StlCmdDebugRerun >> request [
	| m |
	m := self dict.
	m at: 'session' put: (args required: 'SESSION').
	args done.
	^ 'debug.rerun' -> m
]
