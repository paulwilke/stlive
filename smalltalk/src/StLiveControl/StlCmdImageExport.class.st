"
stlive image export OUT [--keep-server] --force: the running image saves itself as OUT (without the stlive server
unless --keep-server) and quits; the sources file is copied next to it (Rust: ImageCmd::Export, main::export_image).
"
Class {
	#name : 'StlCmdImageExport',
	#superclass : 'StlCommand',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdImageExport class >> paths [
	^ #( 'image export' )
]

{ #category : 'running' }
StlCmdImageExport >> run [
	| keep force out abs target r ok sources |
	keep := args flag: '--keep-server'.
	force := args flag: '--force'.
	out := StlLifecycle checkedPath: (args required: 'OUT') for: '<OUT>'.
	args done.
	force ifFalse: [
		^ StlError code: 'confirmation_required' message: 'Export saves the image under the new name and ends this instance; add --force.' exit: 2 ].
	"Rust: current_dir().unwrap_or_default().join(out), so without a working directory the path stays relative"
	abs := ((out beginsWith: '/') or: [ cli connection cwdMissing ])
		ifTrue: [ out ]
		ifFalse: [ StlLifecycle join: cli cwd name: out ].
	(StlLifecycle extensionOf: abs) = 'image' ifFalse: [ abs := StlLifecycle path: abs withExtension: 'image' ].
	StlLifecycle quietly: [ StlFiles ensureDirectory: (cli absolute: (StlLifecycle parentOf: abs)) asFileReference ].
	target := cli target.
	"Ctrl-C ends it where it is, as it kills the Rust CLI: no wait, kill or sources copy after that point."
	cli connection cancellableDo: [
		r := cli
			call: 'image.export'
			args: (OrderedDictionary new at: 'path' put: abs; at: 'keep_server' put: keep; at: 'force' put: true; yourself)
			timeoutMs: 60000.
		(r isDictionary and: [ (r at: 'ok' ifAbsent: [ nil ]) == true ]) ifTrue: [
			self waitForEnd: target.
			ok := (cli absolute: abs) asFileReference exists.
			sources := self copySourcesOf: target nextTo: abs ] ].
	(r isDictionary and: [ (r at: 'ok' ifAbsent: [ nil ]) == true ]) ifFalse: [ ^ cli emit: r exit: 1 ].
	cli finish: (OrderedDictionary new
		at: 'ok' put: ok;
		at: 'result' put: (OrderedDictionary new
			at: 'image' put: abs;
			at: 'changes' put: (StlLifecycle path: abs withExtension: 'changes');
			at: 'sources' put: sources;
			at: 'server_removed' put: keep not;
			at: 'note' put: 'Start it with your VM and your own startup script; this image has no stlive port.';
			yourself);
		yourself)
]

{ #category : 'running' }
StlCmdImageExport >> waitForEnd: aTarget [
	"The image saves itself and quits: wait up to 60 s, then kill it; its port and pid files go."
	| deadline |
	deadline := Time millisecondClockValue + 60000.
	[ Time millisecondClockValue < deadline and: [ aTarget alive ] ] whileTrue: [ (Delay forMilliseconds: 200) wait ].
	aTarget alive ifTrue: [ aTarget pid ifNotNil: [ :p | StlPosix killHard: p ] ].
	(aTarget path: 'port.json') ensureDelete.
	(aTarget path: 'pid') ensureDelete
]

{ #category : 'running' }
StlCmdImageExport >> is: aFileReference sameFileAs: aPathString [
	"Both resolve to the same existing file (symlinks followed)."
	| a b |
	a := StlPosix realpath: aFileReference fullName.
	b := StlPosix realpath: (cli absolute: aPathString).
	^ a notNil and: [ a = b ]
]

{ #category : 'running' }
StlCmdImageExport >> copySourcesOf: aTarget nextTo: anImagePath [
	"Copy every *.sources file next to the instance's image beside the exported image; answer the last one copied.
	When the destination is that file itself (the export goes into the instance's own directory), Rust's fs::copy
	truncates it (on macOS: the shared template sources, through the link) and reports it as copied. Here it is left
	alone and reported the same way, so the output equals Rust's without destroying the template."
	| image dir destDir sources |
	image := aTarget config at: 'image' ifAbsent: [ nil ].
	image isString ifFalse: [ ^ nil ].
	dir := StlLifecycle file: (StlLifecycle parentOf: image) cli: cli.
	dir isDirectory ifFalse: [ ^ nil ].
	destDir := StlLifecycle parentOf: anImagePath.
	sources := nil.
	dir children do: [ :e |
		(StlLifecycle extensionOf: e basename) = 'sources' ifTrue: [
			| dest |
			dest := StlLifecycle join: destDir name: e basename.
			((self is: e sameFileAs: dest) or: [ ([ StlFiles copy: e to: (cli absolute: dest) asFileReference ] on: Error do: [ :err | false ]) == true ])
				ifTrue: [ sources := dest ] ] ].
	^ sources
]
