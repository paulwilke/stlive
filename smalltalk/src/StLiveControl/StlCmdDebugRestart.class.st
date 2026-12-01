"
stlive debug restart SESSION [N] [--frame N] [--timeout MS]: unwind to a frame and restart it (main.rs
DebugCmd::Restart). The positional frame wins over --frame (default 0); --timeout is also the read timeout.
"
Class {
	#name : 'StlCmdDebugRestart',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdDebugRestart class >> paths [
	^ #( 'debug restart' )
]

{ #category : 'running' }
StlCmdDebugRestart >> request [
	| frame m |
	frame := args integer: '--frame'.
	self takeTimeout.
	m := self dict.
	m at: 'session' put: (args required: 'SESSION').
	m at: 'frame' put: (self frameAt: (args nextInteger: 'FRAME_POS') option: frame).
	args done.
	self put: 'timeout' value: timeout in: m.
	^ 'debug.restart' -> m
]
