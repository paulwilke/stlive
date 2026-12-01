"
stlive drift --package P | --all --dir D: compare the image with the Tonel files (main::drift_cmd, in StlSave).
"
Class {
	#name : 'StlCmdDrift',
	#superclass : 'StlCommand',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdDrift class >> paths [
	^ #( 'drift' )
]

{ #category : 'running' }
StlCmdDrift >> run [
	| package all dir answer |
	Processor activeProcess priority: Processor userBackgroundPriority.
	package := args option: '--package'.
	all := args flag: '--all'.
	dir := args option: '--dir'.
	args done.
	StlCmdSave checkDir: dir.
	cli logAs: self logLabel summary: (all ifTrue: [ '--all' ] ifFalse: [ package ifNil: [ '' ] ]).
	answer := (StlSave cli: cli cwd: cli cwd dir: dir) driftPackage: package all: all.
	cli finish: answer first exit: answer second
]
