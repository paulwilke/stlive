"
stlive changes list [--offset N] [--limit N] [--since N]: the recorded changes (also those made by eval or the IDE);
--since N lists the entries after index N (main.rs, ChangesCmd::List). One request, the answer printed unchanged.
"
Class {
	#name : 'StlCmdChangesList',
	#superclass : 'StlCmdChanges',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdChangesList class >> paths [
	^ #( 'changes list' )
]

{ #category : 'running' }
StlCmdChangesList >> request [
	| since offset limit m |
	offset := self u64Option: '--offset' label: '<OFFSET>'.
	limit := self u64Option: '--limit' label: '<LIMIT>'.
	since := self u64Option: '--since' label: '<SINCE>'.
	args done.
	"main.rs inserts since, offset, limit in this order"
	m := self dict.
	self put: 'since' value: since in: m.
	self put: 'offset' value: offset in: m.
	self put: 'limit' value: limit in: m.
	^ 'changes.list' -> m
]
