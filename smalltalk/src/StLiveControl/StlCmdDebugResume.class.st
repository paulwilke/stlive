"
stlive debug resume SESSION [--value EXPR] [--timeout MS]: continue the suspended execution (main.rs
DebugCmd::Resume); --timeout is also the read timeout.
"
Class {
	#name : 'StlCmdDebugResume',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdDebugResume class >> paths [
	^ #( 'debug resume' )
]

{ #category : 'running' }
StlCmdDebugResume >> request [
	| value m |
	value := args option: '--value'.
	self takeTimeout.
	m := self dict.
	m at: 'session' put: (args required: 'SESSION').
	args done.
	self put: 'value' value: value in: m.
	self put: 'timeout' value: timeout in: m.
	^ 'debug.resume' -> m
]
