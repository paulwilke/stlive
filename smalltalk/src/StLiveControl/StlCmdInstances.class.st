"
stlive instances (alias list) [--prune-temporary]: the instances of the state directory (every <name>.config.json),
with the temporary ones of test run --fresh and the orphaned ones marked; --prune-temporary stops and deletes the
orphaned ones (Rust: Cmd::Instances, main::list_instances).
"
Class {
	#name : 'StlCmdInstances',
	#superclass : 'StlCommand',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdInstances class >> paths [
	^ #( 'instances' 'list' )
]

{ #category : 'running' }
StlCmdInstances >> run [
	| prune target list pruned |
	prune := args flag: '--prune-temporary'.
	args done.
	target := cli target.
	list := OrderedCollection new.
	pruned := OrderedCollection new.
	(self instanceNamesIn: target dir) do: [ :n |
		| i entry |
		i := target withName: n.
		entry := self entryFor: i.
		list add: entry.
		((entry at: 'orphaned') and: [ prune ]) ifTrue: [
			StlLifecycle stopQuiet: i cli: cli.
			i removeFiles.
			pruned add: n ] ].
	cli emit: (StlLifecycle ok: (OrderedDictionary new
		at: 'state_dir' put: target stateDir;
		at: 'instances' put: list asArray;
		at: 'pruned' put: pruned asArray;
		yourself))
]

{ #category : 'running' }
StlCmdInstances >> instanceNamesIn: aDirectory [
	"Names of the <name>.config.json entries, in Rust's byte order."
	| suffix |
	suffix := '.config.json'.
	aDirectory isDirectory ifFalse: [ ^ #() ].
	^ ((aDirectory children collect: [ :e | e basename ])
		select: [ :b | b endsWith: suffix ]
		thenCollect: [ :b | b allButLast: suffix size ]) asSortedCollection: [ :a :b | StlTonel before: a than: b ]
]

{ #category : 'running' }
StlCmdInstances >> entryFor: anInstance [
	| info temporary |
	info := anInstance portInfo.
	temporary := anInstance isTemporary.
	^ OrderedDictionary new
		at: 'name' put: anInstance name;
		at: 'pharo' put: (anInstance config at: 'pharo' ifAbsent: [ nil ]);
		at: 'running' put: (anInstance alive and: [ info notNil ]);
		at: 'port' put: (StlLifecycle port: info);
		at: 'pid' put: (self pidOf: anInstance);
		at: 'temporary' put: temporary;
		at: 'orphaned' put: (temporary and: [ StlLifecycle isOrphaned: anInstance ]);
		yourself
]

{ #category : 'running' }
StlCmdInstances >> pidOf: anInstance [
	"Instance::pid: the trimmed pid file parsed as i32."
	^ (StlFiles readText: (anInstance path: 'pid')) ifNotNil: [ :t | StlLifecycle parseI32: t stlTrim ]
]
