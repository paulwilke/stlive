"
stlive open-ui URL [--browser B]: open URL in a chromeless app window (Rust: Cmd::OpenUi, main::open_ui).
macOS: `open -na <browser, default Google Chrome> --args --app=URL`; elsewhere the first Chrome/Chromium/Edge found
(or --browser) is started with --app=URL. What the launcher prints goes to stderr (Rust lets it inherit stdout and
stderr).
"
Class {
	#name : 'StlCmdOpenUi',
	#superclass : 'StlCommand',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdOpenUi class >> paths [
	^ #( 'open-ui' )
]

{ #category : 'running' }
StlCmdOpenUi >> run [
	| browser url |
	browser := (args option: '--browser') ifNotNil: [ :b | StlLifecycle checkedValue: b for: '--browser' ].
	url := args required: 'URL'.
	args done.
	cli logAs: self logLabel summary: (StlCli short: url).
	OSPlatform current isMacOS
		ifTrue: [ self openOnMac: url browser: (browser ifNil: [ 'Google Chrome' ]) ]
		ifFalse: [ self openElsewhere: url browser: browser ].
	cli emit: (StlLifecycle ok: (OrderedDictionary new at: 'opened' put: url; yourself))
]

{ #category : 'running' }
StlCmdOpenUi >> openOnMac: url browser: aName [
	"`open -na NAME --args --app=URL`, waited for without a time limit (Rust: status()); its output is passed on, a
	failure is open_failed with Rust's ExitStatus text. A cancel (Ctrl-C) ends the wait."
	| outFile child code text |
	(StlLifecycle spawnError: 'open' env: (StlLifecycle callerEnvironment: cli) cli: cli) ifNotNil: [ :err |
		^ StlError code: 'open_failed' message: err exit: 1 ].
	outFile := StlProcess scratchDir / (StlProcess nextId , '.out').
	child := StlProcess
		start: { 'open'. '-na'. aName. '--args'. '--app=' , url }
		env: (StlLifecycle callerEnvironment: cli)
		cwd: cli cwd
		output: outFile fullName.
	code := cli connection cancellableDo: [
		[ [ child waitMs: 3600000 ] whileFalse.
		child exitCodeAndCleanUp ] ifCurtailed: [ outFile ensureDelete ] ].
	text := (StlFiles readText: outFile) ifNil: [ '' ].
	outFile ensureDelete.
	text ifNotEmpty: [ cli connection err: text ].
	code = 0 ifTrue: [ ^ self ].
	StlError code: 'open_failed' message: 'browser launcher exited with ' , (StlCommandLine statusText: code) exit: 1
]

{ #category : 'running' }
StlCmdOpenUi >> openElsewhere: url browser: aBrowserOrNil [
	"Linux: start the first candidate found in PATH, detached, with --app=URL."
	| env candidates last |
	env := StlLifecycle callerEnvironment: cli.
	candidates := aBrowserOrNil
		ifNil: [ #( 'google-chrome' 'chromium' 'chromium-browser' 'microsoft-edge' ) ]
		ifNotNil: [ { aBrowserOrNil } ].
	last := 'no Chrome/Chromium/Edge found; pass --browser'.
	candidates do: [ :c |
		(StlLifecycle spawnError: c env: env cli: cli)
			ifNil: [
				StlProcess spawn: { c. '--app=' , url } env: env cwd: cli cwd output: nil.
				^ self ]
			ifNotNil: [ :err | last := err ] ].
	StlError code: 'open_failed' message: last exit: 1
]
