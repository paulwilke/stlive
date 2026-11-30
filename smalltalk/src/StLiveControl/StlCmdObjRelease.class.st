"
stlive obj release [REF] [--all]: forget a reference, or all of them (main.rs ObjCmd::Release).
"
Class {
	#name : 'StlCmdObjRelease',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdObjRelease class >> paths [
	^ #( 'obj release' )
]

{ #category : 'running' }
StlCmdObjRelease >> request [
	| all m |
	all := args flag: '--all'.
	m := self dict.
	self put: 'ref' value: args next in: m.
	args done.
	all ifTrue: [ m at: 'all' put: true ].
	^ 'obj.release' -> m
]
