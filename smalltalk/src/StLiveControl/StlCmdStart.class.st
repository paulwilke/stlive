"
stlive start [--vm VM] [--image IMAGE] [--gui | --gtk] [--vm-arg ARG ...] [--pharo N]: start the work image headless in
the background and wait for its port (Rust: Cmd::Start, main::start / start_quiet, ported in StlLifecycle).
--vm and --image default to STLIVE_VM and STLIVE_IMAGE; --vm-arg takes values that start with '-'.
"
Class {
	#name : 'StlCmdStart',
	#superclass : 'StlCommand',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdStart class >> paths [
	^ #( 'start' )
]

{ #category : 'running' }
StlCmdStart >> run [
	| opts target result |
	opts := self startOptions.
	args done.
	cli stateDirCreating: true.
	target := cli target.
	result := cli connection cancellableDo: [ StlLifecycle startQuiet: target cli: cli opts: opts ].
	cli emit: (StlLifecycle ok: result)
]

{ #category : 'running' }
StlCmdStart >> startOptions [
	"StartOpts as a dictionary. --vm-arg first: its values may look like the other options."
	| opts vmArgs gui gtk |
	opts := Dictionary new.
	vmArgs := args options: '--vm-arg'.
	opts at: 'vm_args' put: vmArgs.
	opts at: 'vm' put: ((StlLifecycle pathOption: '--vm' args: args) ifNil: [ StlLifecycle envPath: 'STLIVE_VM' cli: cli ]).
	opts at: 'image' put: ((StlLifecycle pathOption: '--image' args: args) ifNil: [ StlLifecycle envPath: 'STLIVE_IMAGE' cli: cli ]).
	gui := args flag: '--gui'.
	gtk := args flag: '--gtk'.
	(gui and: [ gtk ]) ifTrue: [ StlError usage: 'the argument ''--gui'' cannot be used with ''--gtk''' ].
	opts at: 'gui' put: gui.
	opts at: 'gtk' put: gtk.
	opts at: 'pharo' put: (StlLifecycle integerOption: '--pharo' args: args max: 4294967295).
	^ opts
]
