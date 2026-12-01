"
stlive status: image identity and status.
"
Class {
	#name : 'StlCmdStatus',
	#superclass : 'StlCommand',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdStatus class >> paths [
	^ #( 'status' )
]

{ #category : 'running' }
StlCmdStatus >> request [
	args done.
	^ 'status' -> self dict
]
