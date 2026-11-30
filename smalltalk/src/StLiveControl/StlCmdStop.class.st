"
stlive stop [--force]: stop the work image (Rust: Cmd::Stop, main::stop). Without --force an image that holds
suspended debug sessions, unsaved changes or object references is not stopped: confirmation_required (exit 2) says
what would be lost (would_lose). A temporary instance (test run --fresh --keep) loses its files with the stop.
"
Class {
	#name : 'StlCmdStop',
	#superclass : 'StlCommand',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdStop class >> paths [
	^ #( 'stop' )
]

{ #category : 'running' }
StlCmdStop >> run [
	| force target |
	force := args flag: '--force'.
	args done.
	target := cli target.
	"Ctrl-C ends it where it is, as it kills the Rust CLI: no SIGKILL of the image, its files stay."
	cli connection cancellableDo: [
		(force not and: [ target aliveWithPort ]) ifTrue: [ self confirmNothingIsLost: target ].
		StlLifecycle stopQuiet: target cli: cli.
		target isTemporary ifTrue: [ target removeFiles ] ].
	cli emit: (StlLifecycle ok: (OrderedDictionary new at: 'stopped' put: true; yourself))
]

{ #category : 'running' }
StlCmdStop >> confirmNothingIsLost: aTarget [
	"Signal confirmation_required when the image reports state that a stop would discard. A hung or vanished image
	has nothing left to ask about."
	| status losses command r |
	status := [ cli callTarget: aTarget command: 'status' args: self dict timeoutMs: 5000 ] on: Error do: [ :e | nil ].
	(status isDictionary and: [ (status at: 'ok' ifAbsent: [ nil ]) == true ]) ifFalse: [ ^ self ].
	command := '`stlive -i ' , aTarget name , ' stop --force` (use `stlive image save` first to keep the image state)'.
	losses := StlLifecycle lossesIn: status.
	losses ifNil: [
		^ StlError
			code: 'confirmation_required'
			message: 'Stopping discards all unsaved image state and debug sessions (this image runs an older stlive server that does not report what it holds). Re-run with --force: ' , command , '.'
			exit: 2 ].
	losses ifEmpty: [ ^ self ].
	r := status at: 'result'.
	StlError
		code: 'confirmation_required'
		message: 'Stopping would discard ' , (', ' join: (losses collect: [ :a | a value printString , ' ' , a key ])) , '. Re-run with --force: ' , command , '.'
		exit: 2
		extra: (OrderedDictionary new
			at: 'would_lose' put: (OrderedDictionary new
				at: 'suspended_sessions' put: (r at: 'suspended_sessions' ifAbsent: [ nil ]);
				at: 'unsaved_changes' put: (r at: 'unsaved_changes' ifAbsent: [ nil ]);
				at: 'object_refs' put: (r at: 'object_refs' ifAbsent: [ nil ]);
				yourself);
			yourself)
]
