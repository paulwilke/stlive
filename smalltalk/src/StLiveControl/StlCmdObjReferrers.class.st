"
stlive obj referrers REF [--limit N]: objects that point to this one (main.rs ObjCmd::Referrers).
"
Class {
	#name : 'StlCmdObjReferrers',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdObjReferrers class >> paths [
	^ #( 'obj referrers' )
]

{ #category : 'running' }
StlCmdObjReferrers >> request [
	| limit m |
	limit := args integer: '--limit'.
	m := self dict.
	m at: 'ref' put: (args required: 'REF').
	args done.
	self put: 'limit' value: limit in: m.
	^ 'obj.referrers' -> m
]
