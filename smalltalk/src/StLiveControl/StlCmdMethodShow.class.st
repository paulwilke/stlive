"
stlive method show 'Class>>selector': source of a method (main.rs MethodCmd::Show).
"
Class {
	#name : 'StlCmdMethodShow',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdMethodShow class >> paths [
	^ #( 'method show' )
]

{ #category : 'running' }
StlCmdMethodShow >> request [
	| m |
	m := self dict.
	m at: 'target' put: (args required: 'TARGET').
	args done.
	^ 'method.show' -> m
]
