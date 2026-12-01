"
stlive method compile CLASS [SOURCE | -] [--source S] [--file F] [--protocol P] [--ui]: compile a method (main.rs
MethodCmd::Compile). The source is --source, else the SOURCE argument; '-' there means stdin. Without either,
--file F is read ('-': stdin), else stdin. Unlike eval, nothing conflicts.
"
Class {
	#name : 'StlCmdMethodCompile',
	#superclass : 'StlCmdCall',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdMethodCompile class >> paths [
	^ #( 'method compile' )
]

{ #category : 'running' }
StlCmdMethodCompile >> request [
	| source file protocol ui class sourceArg m |
	source := args option: '--source'.
	file := args path: '--file'.
	protocol := args option: '--protocol'.
	ui := args flag: '--ui'.
	class := args required: 'CLASS'.
	sourceArg := args next.
	args done.
	m := self dict.
	m at: 'class' put: class.
	m at: 'source' put: (self sourceFrom: (source ifNil: [ sourceArg ]) file: file).
	self put: 'protocol' value: protocol in: m.
	ui ifTrue: [ m at: 'ui' put: true ].
	^ 'method.compile' -> m
]

{ #category : 'running' }
StlCmdMethodCompile >> sourceFrom: aSourceOrNil file: aFileOrNil [
	"main.rs: a source other than '-' as given; '-' reads stdin; else --file (stdin for '-'); else stdin."
	aSourceOrNil ifNotNil: [ ^ aSourceOrNil = '-' ifTrue: [ cli readStdin ] ifFalse: [ aSourceOrNil ] ].
	(aFileOrNil notNil and: [ aFileOrNil ~= '-' ]) ifTrue: [ ^ cli readFile: aFileOrNil ].
	^ cli readStdin
]
