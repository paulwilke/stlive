"
stlive image info: version, image file, packages, unsaved changes, sessions (main.rs ImageCmd::Info).
"
Class {
	#name : 'StlCmdImageInfo',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdImageInfo class >> paths [
	^ #( 'image info' )
]

{ #category : 'running' }
StlCmdImageInfo >> request [
	args done.
	^ 'image.info' -> self dict
]
