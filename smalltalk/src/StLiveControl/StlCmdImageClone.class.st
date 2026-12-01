"
stlive image clone NAME [--start]: save this instance's image and register a copy as instance NAME (same VM and
sources file); --start starts it right away (Rust: ImageCmd::Clone, main::clone_image).
"
Class {
	#name : 'StlCmdImageClone',
	#superclass : 'StlCommand',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdImageClone class >> paths [
	^ #( 'image clone' )
]

{ #category : 'running' }
StlCmdImageClone >> run [
	| startIt name target cfg vm image saved newImage clone started |
	startIt := args flag: '--start'.
	name := args required: 'NAME'.
	args done.
	target := cli target.
	cfg := target config.
	vm := cfg at: 'vm' ifAbsent: [ nil ].
	image := cfg at: 'image' ifAbsent: [ nil ].
	(vm isString and: [ image isString ]) ifFalse: [
		^ StlError code: 'missing_config' message: 'Instance ''' , target name , ''' has no recorded VM/image; start it first' exit: 2 ].
	"Ctrl-C ends it where it is, as it kills the Rust CLI: no copies, config or clone VM after that point."
	started := cli connection cancellableDo: [
		saved := cli call: 'image.save' args: self dict timeoutMs: 120000.
		(saved isDictionary and: [ (saved at: 'ok' ifAbsent: [ nil ]) == true ])
			ifTrue: [
				newImage := self copyImage: image as: name.
				clone := target withName: name.
				StlLifecycle quietly: [
					clone writeConfig: (OrderedDictionary new
						at: 'vm' put: vm;
						at: 'image' put: newImage;
						at: 'pharo' put: (cfg at: 'pharo' ifAbsent: [ nil ]);
						yourself) ].
				startIt ifTrue: [
					StlLifecycle
						startQuiet: clone
						cli: cli
						opts: (Dictionary new at: 'vm' put: vm; at: 'image' put: newImage; yourself) ] ] ].
	(saved isDictionary and: [ (saved at: 'ok' ifAbsent: [ nil ]) == true ]) ifFalse: [ ^ cli emit: saved exit: 1 ].
	startIt ifTrue: [ ^ cli emit: (StlLifecycle ok: started) ].
	cli emit: (StlLifecycle ok: (OrderedDictionary new
		at: 'instance' put: name;
		at: 'image' put: newImage;
		at: 'start' put: 'stlive -i ' , name , ' start';
		yourself))
]

{ #category : 'running' }
StlCmdImageClone >> copyImage: image as: name [
	"Copy the image and its changes file next to it under the new name; answer the new image path as displayed."
	| dir newImage newChanges |
	dir := StlLifecycle parentOf: image.
	newImage := StlLifecycle join: dir name: name , '.image'.
	newChanges := StlLifecycle join: dir name: name , '.changes'.
	(self file: newImage) exists ifTrue: [
		^ StlError code: 'exists' message: newImage , ' already exists' exit: 1 ].
	self copy: image to: newImage.
	self copy: (StlLifecycle path: image withExtension: 'changes') to: newChanges.
	^ newImage
]

{ #category : 'running' }
StlCmdImageClone >> copy: source to: destination [
	"fs::copy; a failure is copy_failed with the io::Error text. The source is opened and checked first (open error,
	then not a regular file), then the destination."
	(StlPosix accessErrno: (self file: source) fullName mode: 4) ifNotNil: [ :errno |
		^ StlError code: 'copy_failed' message: (StlPosix ioErrorText: errno) exit: 1 ].
	(self file: source) isFile ifFalse: [
		^ StlError code: 'copy_failed' message: 'the source path is neither a regular file nor a symlink to a regular file' exit: 1 ].
	(self file: destination) isDirectory ifTrue: [
		^ StlError code: 'copy_failed' message: 'Is a directory (os error 21)' exit: 1 ].
	[ StlFiles copy: (self file: source) to: (self file: destination) ]
		on: StlError
		do: [ :e | ^ StlError code: 'copy_failed' message: e messageText exit: 1 ]
]

{ #category : 'running' }
StlCmdImageClone >> file: aPath [
	^ StlLifecycle file: aPath cli: cli
]
