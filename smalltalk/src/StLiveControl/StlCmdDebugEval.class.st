"
stlive debug eval SESSION [CODE | -] [--file F] [--print-limit N] [--frame N] [--timeout MS] [--full] [--no-session]
[--ui]: evaluate code in a frame (main.rs DebugCmd::Eval). Code as for eval (CODE and --file conflict);
'frame' (default 0) is always sent; --timeout is also the read timeout.
"
Class {
	#name : 'StlCmdDebugEval',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdDebugEval class >> paths [
	^ #( 'debug eval' )
]

{ #category : 'running' }
StlCmdDebugEval >> request [
	| file printLimit frame full noSession ui session code m |
	file := args path: '--file'.
	printLimit := self takePrintLimit.
	frame := (args integer: '--frame') ifNil: [ 0 ].
	self takeTimeout.
	full := args flag: '--full'.
	noSession := args flag: '--no-session'.
	ui := args flag: '--ui'.
	session := args required: 'SESSION'.
	code := args next.
	args done.
	m := self dict.
	m at: 'session' put: session.
	m at: 'code' put: (self code: code file: file).
	self put: 'print_limit' value: printLimit in: m.
	m at: 'frame' put: frame.
	full ifTrue: [ m at: 'full' put: true ].
	noSession ifTrue: [ m at: 'no_session' put: true ].
	ui ifTrue: [ m at: 'ui' put: true ].
	self put: 'timeout' value: timeout in: m.
	^ 'debug.eval' -> m
]
