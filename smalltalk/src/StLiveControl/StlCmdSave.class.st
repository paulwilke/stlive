"
stlive save --package P | --all --dir D [--dry-run] [--verify] [--force]: write the changes made through stlive
back to Tonel files (main::save_changes, ported in StlSave).
A Ctrl-C (the launcher's cancel, or its end) stops it where it is, as it kills the Rust CLI: files written so far
stay, the changes are not marked saved, nothing is printed or logged.
"
Class {
	#name : 'StlCmdSave',
	#superclass : 'StlCommand',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdSave class >> paths [
	^ #( 'save' )
]

{ #category : 'running' }
StlCmdSave >> run [
	| package all dir dryRun verify force answer |
	"Below the acceptor and the other connections: a long save must not keep other commands from being served."
	Processor activeProcess priority: Processor userBackgroundPriority.
	package := args option: '--package'.
	all := args flag: '--all'.
	dir := args option: '--dir'.
	dryRun := args flag: '--dry-run'.
	verify := args flag: '--verify'.
	force := args flag: '--force'.
	args done.
	self class checkDir: dir.
	cli logAs: self logLabel summary: (all ifTrue: [ '--all' ] ifFalse: [ package ifNil: [ '' ] ]).
	answer := cli connection cancellableDo: [
		(StlSave cli: cli cwd: cli cwd dir: dir)
			umask: StlFiles umask;
			savePackage: package all: all dryRun: dryRun verify: verify force: force ].
	cli finish: answer first exit: answer second
]

{ #category : 'checking' }
StlCmdSave class >> checkDir: dir [
	dir ifNil: [ StlError usage: 'the following required argument was not provided: --dir <DIR>' ].
	dir isEmpty ifTrue: [ StlError usage: 'a value is required for ''--dir <DIR>'' but none was supplied' ]
]
