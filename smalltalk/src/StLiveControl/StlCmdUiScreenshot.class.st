"
stlive ui screenshot [--window W] [--out FILE]: PNG of the world or one window (main.rs UiCmd::Screenshot). The
path sent is absolute: --out, or <state dir>/screenshots/<instance>-<ms>.png; a relative one is joined to the
working directory without normalising it (PathBuf::join).
"
Class {
	#name : 'StlCmdUiScreenshot',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdUiScreenshot class >> paths [
	^ #( 'ui screenshot' )
]

{ #category : 'running' }
StlCmdUiScreenshot >> request [
	| window out m |
	window := args option: '--window'.
	out := args path: '--out'.
	args done.
	m := self dict.
	m at: 'path' put: (self class join: cli cwd with: (out ifNil: [ self defaultPath ])).
	self put: 'window' value: window in: m.
	^ 'ui.screenshot' -> m
]

{ #category : 'running' }
StlCmdUiScreenshot >> defaultPath [
	"<state dir>/screenshots/<instance>-<milliseconds since the Unix epoch>.png"
	| ms |
	ms := (DateAndTime now - DateAndTime unixEpoch) asMilliSeconds.
	^ self class
		join: (self class join: cli stateDir with: 'screenshots')
		with: cli instance , '-' , ms printString , '.png'
]

{ #category : 'paths' }
StlCmdUiScreenshot class >> join: aBase with: aPath [
	"Rust's Path::join on Unix: an absolute path replaces the base, else one separator between them."
	(aPath beginsWith: '/') ifTrue: [ ^ aPath ].
	aBase isEmpty ifTrue: [ ^ aPath ].
	^ (aBase last = $/) ifTrue: [ aBase , aPath ] ifFalse: [ aBase , '/' , aPath ]
]
