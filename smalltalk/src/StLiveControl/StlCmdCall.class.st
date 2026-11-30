"
Abstract: a command of main.rs's common path, whose branch in main() builds one request (cmd, args, timeout_ms) and
falls through to the call and emit at the end of main(). Subclasses answer `cmd -> args` in `request`.

The helpers are the clap details several of them share: --timeout (sent to the image and also the read timeout,
timeout + 15 s), --print-limit with its environment default STLIVE_PRINT_LIMIT, the frame position (a positional
wins over --frame, default 0), and code from an argument, --file or stdin (CODE and --file conflict).
"
Class {
	#name : 'StlCmdCall',
	#superclass : 'StlCommand',
	#instVars : [
		'timeout'
	],
	#package : 'StLiveControl'
}

{ #category : 'running' }
StlCmdCall >> defaultTimeoutMs [
	"timeout_ms.unwrap_or(30_000)"
	^ 30000
]

{ #category : 'running' }
StlCmdCall >> timeoutMs [
	"main.rs: Duration::from_millis(timeout_ms.unwrap_or(30_000) + 15_000), in u64: it wraps (a sum of 0 is no
	read timeout), as StlCmdTestRun's budgets."
	^ StlCmdTestRun budgetMs: (timeout ifNil: [ self defaultTimeoutMs ]) + 15000
]

{ #category : 'options' }
StlCmdCall >> takeTimeout [
	"--timeout MS: sent to the image, and the read timeout of the request."
	^ timeout := args integer: '--timeout'
]

{ #category : 'options' }
StlCmdCall >> takePrintLimit [
	"--print-limit N, else STLIVE_PRINT_LIMIT. clap reads the variable even when it is empty (then it is invalid)."
	| value |
	value := (args option: '--print-limit') ifNil: [ cli env at: 'STLIVE_PRINT_LIMIT' ifAbsent: [ nil ] ].
	^ value ifNotNil: [ StlArgs parseInteger: value for: '--print-limit' ]
]

{ #category : 'options' }
StlCmdCall >> frameAt: aPositionalOrNil option: anOptionOrNil [
	"frame_pos.or(frame).unwrap_or(0)"
	^ aPositionalOrNil ifNil: [ anOptionOrNil ifNil: [ 0 ] ]
]

{ #category : 'options' }
StlCmdCall >> code: aCodeOrNil file: aFileOrNil [
	"The code of an eval: CODE conflicts with --file (clap conflicts_with, even for '-'), then main::code_from."
	(aCodeOrNil notNil and: [ aFileOrNil notNil ]) ifTrue: [
		StlError usage: 'the argument ''[CODE]'' cannot be used with ''--file <FILE>''' ].
	^ cli codeFrom: aCodeOrNil file: aFileOrNil
]
