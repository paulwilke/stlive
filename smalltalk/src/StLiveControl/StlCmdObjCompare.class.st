"
stlive obj compare A B: identity, equality and class of two objects (main.rs ObjCmd::Compare).
"
Class {
	#name : 'StlCmdObjCompare',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdObjCompare class >> paths [
	^ #( 'obj compare' )
]

{ #category : 'running' }
StlCmdObjCompare >> request [
	| m |
	m := self dict.
	m at: 'a' put: (args required: 'A').
	m at: 'b' put: (args required: 'B').
	args done.
	^ 'obj.compare' -> m
]
