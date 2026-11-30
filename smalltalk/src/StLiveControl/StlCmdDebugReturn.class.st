"
stlive debug return SESSION VALUE [N] [--frame N] [--timeout MS]: make a frame return a value and continue
(main.rs DebugCmd::Return). The positional frame wins over --frame (default 0); --timeout is also the read timeout.
"
Class {
	#name : 'StlCmdDebugReturn',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdDebugReturn class >> paths [
	^ #( 'debug return' )
]

{ #category : 'running' }
StlCmdDebugReturn >> request [
	| frame m |
	frame := args integer: '--frame'.
	self takeTimeout.
	m := self dict.
	m at: 'session' put: (args required: 'SESSION').
	m at: 'value' put: (args required: 'VALUE').
	m at: 'frame' put: (self frameAt: (args nextInteger: 'FRAME_POS') option: frame).
	args done.
	self put: 'timeout' value: timeout in: m.
	^ 'debug.return' -> m
]
