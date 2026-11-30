"
stlive load BASELINE --repository URL [--group G ...] [--prune] [--protect-unsaved] [--timeout MS]: load a Metacello
baseline (main.rs Cmd::Load). 'groups' is always sent (an array); the read timeout is (--timeout or 600000) + 15 s.
"
Class {
	#name : 'StlCmdLoad',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdLoad class >> paths [
	^ #( 'load' )
]

{ #category : 'running' }
StlCmdLoad >> request [
	| repository groups prune protect m |
	repository := args option: '--repository'.
	groups := args multiple: '--group'.
	prune := args flag: '--prune'.
	protect := args flag: '--protect-unsaved'.
	self takeTimeout.
	m := self dict.
	m at: 'name' put: (args required: 'BASELINE').
	args done.
	repository ifNil: [ StlError usage: 'the following required argument was not provided: --repository <REPOSITORY>' ].
	m at: 'repository' put: repository.
	m at: 'groups' put: groups.
	prune ifTrue: [ m at: 'prune' put: true ].
	protect ifTrue: [ m at: 'protect_unsaved' put: true ].
	self put: 'timeout' value: timeout in: m.
	^ 'load.baseline' -> m
]

{ #category : 'running' }
StlCmdLoad >> defaultTimeoutMs [
	"main.rs: Some(timeout.unwrap_or(600_000))."
	^ 600000
]
