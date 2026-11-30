"
stlive ui press TARGET [--window W] [--timeout MS]: press a button by its label inside the UI process (main.rs
UiCmd::Press); --timeout is also the read timeout.
"
Class {
	#name : 'StlCmdUiPress',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdUiPress class >> paths [
	^ #( 'ui press' )
]

{ #category : 'running' }
StlCmdUiPress >> request [
	| window m |
	window := args option: '--window'.
	self takeTimeout.
	m := self dict.
	m at: 'target' put: (args required: 'TARGET').
	args done.
	self put: 'window' value: window in: m.
	self put: 'timeout' value: timeout in: m.
	^ 'ui.press' -> m
]
