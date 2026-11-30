"
stlive ping: check reachability.
"
Class {
	#name : 'StlCmdPing',
	#superclass : 'StlCommand',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdPing class >> paths [
	^ #( 'ping' )
]

{ #category : 'running' }
StlCmdPing >> request [
	args done.
	^ 'ping' -> self dict
]
