"
stlive method remove CLASS SELECTOR [--force]: remove a method (main.rs MethodCmd::Remove); 'force' is always sent.
"
Class {
	#name : 'StlCmdMethodRemove',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdMethodRemove class >> paths [
	^ #( 'method remove' )
]

{ #category : 'running' }
StlCmdMethodRemove >> request [
	| force m |
	force := args flag: '--force'.
	m := self dict.
	m at: 'class' put: (args required: 'CLASS').
	m at: 'selector' put: (args required: 'SELECTOR').
	args done.
	m at: 'force' put: force.
	^ 'method.remove' -> m
]
