"
stlive class create NAME [--superclass S] [--ivars 'a b'] [--package P] [--trait] [--traits 'TFoo + TBar']
[--class-ivars 'x'] [--class-vars 'Y'] [--comment C]: create or redefine a class, or a trait (main.rs
ClassCmd::Create).
"
Class {
	#name : 'StlCmdClassCreate',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdClassCreate class >> paths [
	^ #( 'class create' )
]

{ #category : 'running' }
StlCmdClassCreate >> request [
	| superclass ivars package trait traits classIvars classVars comment m |
	superclass := args option: '--superclass'.
	ivars := args option: '--ivars'.
	package := args option: '--package'.
	trait := args flag: '--trait'.
	traits := args option: '--traits'.
	classIvars := args option: '--class-ivars'.
	classVars := args option: '--class-vars'.
	comment := args option: '--comment'.
	m := self dict.
	m at: 'name' put: (args required: 'NAME').
	args done.
	trait ifTrue: [ m at: 'trait' put: true ].
	self put: 'traits' value: traits in: m.
	self put: 'class_ivars' value: classIvars in: m.
	self put: 'class_vars' value: classVars in: m.
	self put: 'comment' value: comment in: m.
	self put: 'superclass' value: superclass in: m.
	self put: 'ivars' value: ivars in: m.
	self put: 'package' value: package in: m.
	^ 'class.create' -> m
]
