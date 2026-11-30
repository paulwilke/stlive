"
A Pharo template (init::Template): the VM, the prepared image and the Pharo major version they are.
"
Class {
	#name : 'StlTemplate',
	#superclass : 'Object',
	#instVars : [
		'vm',
		'image',
		'version'
	],
	#package : 'StLiveControl'
}

{ #category : 'instance creation' }
StlTemplate class >> vm: aVm image: anImage version: aVersion [
	^ self new setVm: aVm image: anImage version: aVersion
]

{ #category : 'initialization' }
StlTemplate >> setVm: aVm image: anImage version: aVersion [
	vm := aVm.
	image := anImage.
	version := aVersion
]

{ #category : 'accessing' }
StlTemplate >> vm [
	^ vm
]

{ #category : 'accessing' }
StlTemplate >> image [
	^ image
]

{ #category : 'accessing' }
StlTemplate >> version [
	^ version
]
