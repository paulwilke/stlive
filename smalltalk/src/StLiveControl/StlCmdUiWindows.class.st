"
stlive ui windows: open windows of a GUI image (main.rs UiCmd::Windows).
"
Class {
	#name : 'StlCmdUiWindows',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdUiWindows class >> paths [
	^ #( 'ui windows' )
]

{ #category : 'running' }
StlCmdUiWindows >> request [
	args done.
	^ 'ui.windows' -> self dict
]
