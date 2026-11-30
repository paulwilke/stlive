"
A failure the control image reports to the launcher as a JSON error object with an exit code, shaped like the Rust
CLI's `error_object`: code, message, then any extra fields (`extra`). A `timeout` raised here means the client
stopped waiting, so it carries client_timeout and may_still_run, as in Rust.
"
Class {
	#name : 'StlError',
	#superclass : 'Error',
	#instVars : [
		'code',
		'exitCode',
		'extra'
	],
	#package : 'StLiveControl'
}

{ #category : 'signalling' }
StlError class >> code: aCode message: aString [
	^ self code: aCode message: aString exit: 1
]

{ #category : 'signalling' }
StlError class >> code: aCode message: aString exit: anInteger [
	^ self new
		code: aCode;
		exitCode: anInteger;
		signal: aString
]

{ #category : 'signalling' }
StlError class >> code: aCode message: aString exit: anInteger extra: aDictionary [
	^ self new
		code: aCode;
		exitCode: anInteger;
		extra: aDictionary;
		signal: aString
]

{ #category : 'signalling' }
StlError class >> usage: aString [
	^ self code: 'usage' message: aString exit: 2
]

{ #category : 'accessing' }
StlError >> code [
	^ code ifNil: [ 'error' ]
]

{ #category : 'accessing' }
StlError >> code: aString [
	code := aString
]

{ #category : 'accessing' }
StlError >> exitCode [
	^ exitCode ifNil: [ 1 ]
]

{ #category : 'accessing' }
StlError >> exitCode: anInteger [
	exitCode := anInteger
]

{ #category : 'accessing' }
StlError >> extra [
	^ extra ifNil: [ extra := OrderedDictionary new ]
]

{ #category : 'accessing' }
StlError >> extra: aDictionary [
	extra := aDictionary
]

{ #category : 'printing' }
StlError >> errorObject [
	"code, message, the timeout markers, then the extra fields (Rust: error_object + inserted keys)."
	| e |
	e := OrderedDictionary new.
	e at: 'code' put: self code.
	e at: 'message' put: self messageText asString.
	self code = 'timeout' ifTrue: [
		e at: 'client_timeout' put: true.
		e at: 'may_still_run' put: true ].
	extra ifNotNil: [ extra keysAndValuesDo: [ :k :v | e at: k put: v ] ].
	^ e
]

{ #category : 'printing' }
StlError >> asResponse [
	^ OrderedDictionary new
		at: 'ok' put: false;
		at: 'error' put: self errorObject;
		yourself
]

{ #category : 'printing' }
StlError >> asJsonBytes [
	^ StlJson bytes: self asResponse
]
