"
stlive obj graph REF [--depth N] [--max-nodes N]: the reachable object graph (main.rs ObjCmd::Graph).
"
Class {
	#name : 'StlCmdObjGraph',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdObjGraph class >> paths [
	^ #( 'obj graph' )
]

{ #category : 'running' }
StlCmdObjGraph >> request [
	| depth maxNodes m |
	depth := args integer: '--depth'.
	maxNodes := args integer: '--max-nodes'.
	m := self dict.
	m at: 'ref' put: (args required: 'REF').
	args done.
	self put: 'depth' value: depth in: m.
	self put: 'max_nodes' value: maxNodes in: m.
	^ 'obj.graph' -> m
]
