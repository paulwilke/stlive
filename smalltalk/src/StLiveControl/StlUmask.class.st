"
The caller's umask of the request running in the active process (StlFiles umask, umask:during:). A dynamic variable,
not a class variable: the control image serves requests side by side, each in its own process.
"
Class {
	#name : 'StlUmask',
	#superclass : 'DynamicVariable',
	#package : 'StLiveControl'
}

{ #category : 'accessing' }
StlUmask >> default [
	^ 8r022
]
