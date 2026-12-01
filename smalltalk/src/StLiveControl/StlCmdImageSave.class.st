"
stlive image save: snapshot the work image to disk (main.rs ImageCmd::Save).
"
Class {
	#name : 'StlCmdImageSave',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdImageSave class >> paths [
	^ #( 'image save' )
]

{ #category : 'running' }
StlCmdImageSave >> request [
	args done.
	^ 'image.save' -> self dict
]
