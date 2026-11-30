"
stlive debug receiver SESSION [N] [--frame N]: receiver of a frame (main.rs DebugCmd::Receiver). The positional frame wins over --frame
(default 0).
"
Class {
	#name : 'StlCmdDebugReceiver',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdDebugReceiver class >> paths [
	^ #( 'debug receiver' )
]

{ #category : 'running' }
StlCmdDebugReceiver >> request [
	| frame m |
	frame := args integer: '--frame'.
	m := self dict.
	m at: 'session' put: (args required: 'SESSION').
	m at: 'frame' put: (self frameAt: (args nextInteger: 'FRAME_POS') option: frame).
	args done.
	^ 'debug.receiver' -> m
]
