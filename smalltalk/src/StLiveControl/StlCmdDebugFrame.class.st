"
stlive debug frame SESSION [INDEX] [--frame N] [--no-source]: one frame in detail (main.rs DebugCmd::Frame).
The positional INDEX wins over --frame (default 0); 'frame' and 'no_source' are always sent.
"
Class {
	#name : 'StlCmdDebugFrame',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdDebugFrame class >> paths [
	^ #( 'debug frame' )
]

{ #category : 'running' }
StlCmdDebugFrame >> request [
	| frame noSource m |
	frame := args integer: '--frame'.
	noSource := args flag: '--no-source'.
	m := self dict.
	m at: 'session' put: (args required: 'SESSION').
	m at: 'frame' put: (self frameAt: (args nextInteger: 'INDEX') option: frame).
	args done.
	m at: 'no_source' put: noSource.
	^ 'debug.frame' -> m
]
