"
stlive debug locals SESSION [N] [--frame N]: arguments and temporaries of a frame (main.rs DebugCmd::Locals). The positional frame wins over --frame
(default 0).
"
Class {
	#name : 'StlCmdDebugLocals',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdDebugLocals class >> paths [
	^ #( 'debug locals' )
]

{ #category : 'running' }
StlCmdDebugLocals >> request [
	| frame m |
	frame := args integer: '--frame'.
	m := self dict.
	m at: 'session' put: (args required: 'SESSION').
	m at: 'frame' put: (self frameAt: (args nextInteger: 'FRAME_POS') option: frame).
	args done.
	^ 'debug.locals' -> m
]
