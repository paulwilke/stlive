"
stlive package list [PATTERN] [--limit N]: packages (main.rs PackageCmd::List): the protocol command find.package,
the pattern '*' when none is given.
"
Class {
	#name : 'StlCmdPackageList',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdPackageList class >> paths [
	^ #( 'package list' )
]

{ #category : 'running' }
StlCmdPackageList >> request [
	| limit m |
	limit := args integer: '--limit'.
	m := self dict.
	m at: 'pattern' put: (args next ifNil: [ '*' ]).
	args done.
	self put: 'limit' value: limit in: m.
	^ 'find.package' -> m
]
