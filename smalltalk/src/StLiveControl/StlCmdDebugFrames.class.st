"
stlive debug frames SESSION [--offset N] [--limit N]: a page of frames (main.rs DebugCmd::Frames).
"
Class {
	#name : 'StlCmdDebugFrames',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdDebugFrames class >> paths [
	^ #( 'debug frames' )
]

{ #category : 'running' }
StlCmdDebugFrames >> request [
	| offset limit m |
	offset := args integer: '--offset'.
	limit := args integer: '--limit'.
	m := self dict.
	m at: 'session' put: (args required: 'SESSION').
	args done.
	self put: 'offset' value: offset in: m.
	self put: 'limit' value: limit in: m.
	^ 'debug.frames' -> m
]
