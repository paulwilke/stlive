"
stlive eval [CODE | -] [--file PATH] [--print-limit N] [--in REF] [--timeout MS] [--full] [--no-session]
[--no-source] [--ui]: evaluate Smalltalk code (main.rs Cmd::Eval). The code is the argument, else --file,
else stdin (main::code_from); CODE and --file conflict. --print-limit defaults to STLIVE_PRINT_LIMIT, and
--timeout is also the read timeout (timeout + 15 s).
"
Class {
	#name : 'StlCmdEval',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdEval class >> paths [
	^ #( 'eval' )
]

{ #category : 'running' }
StlCmdEval >> request [
	| file printLimit receiver full noSession noSource ui code m |
	file := args path: '--file'.
	printLimit := self takePrintLimit.
	receiver := args option: '--in'.
	self takeTimeout.
	full := args flag: '--full'.
	noSession := args flag: '--no-session'.
	noSource := args flag: '--no-source'.
	ui := args flag: '--ui'.
	code := args next.
	args done.
	m := self dict.
	m at: 'code' put: (self code: code file: file).
	self put: 'print_limit' value: printLimit in: m.
	full ifTrue: [ m at: 'full' put: true ].
	noSession ifTrue: [ m at: 'no_session' put: true ].
	noSource ifTrue: [ m at: 'no_source' put: true ].
	ui ifTrue: [ m at: 'ui' put: true ].
	self put: 'in' value: receiver in: m.
	self put: 'timeout' value: timeout in: m.
	^ 'eval' -> m
]
