"
stlive obj var REF NAME: one instance variable (main.rs ObjCmd::Var).
"
Class {
	#name : 'StlCmdObjVar',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdObjVar class >> paths [
	^ #( 'obj var' )
]

{ #category : 'running' }
StlCmdObjVar >> request [
	| m |
	m := self dict.
	m at: 'ref' put: (args required: 'REF').
	m at: 'name' put: (args required: 'NAME').
	args done.
	^ 'obj.var' -> m
]
