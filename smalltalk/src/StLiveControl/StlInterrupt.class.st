"
Signalled in a request's process when the launcher forwards SIGINT or SIGTERM ('C<signal>' LF) to a command that
announced it handles interrupts itself (StlConnection>>announceInterrupts; Rust: signal_hook in testrun.rs). Resumable:
a command that is already finishing resumes it and ends normally, as Rust's FINISHING lock lets the main thread win.
"
Class {
	#name : 'StlInterrupt',
	#superclass : 'Exception',
	#instVars : [
		'signalNumber'
	],
	#package : 'StLiveControl'
}

{ #category : 'instance creation' }
StlInterrupt class >> signalNumber: anInteger [
	^ self new setSignalNumber: anInteger
]

{ #category : 'initialization' }
StlInterrupt >> setSignalNumber: anInteger [
	signalNumber := anInteger
]

{ #category : 'accessing' }
StlInterrupt >> signalNumber [
	^ signalNumber
]

{ #category : 'accessing' }
StlInterrupt >> exitCode [
	"128 + the signal, as the shell reports a process killed by it: 130 for SIGINT, 143 for SIGTERM."
	^ 128 + signalNumber
]

{ #category : 'accessing' }
StlInterrupt >> signalName [
	signalNumber = 2 ifTrue: [ ^ 'SIGINT' ].
	signalNumber = 15 ifTrue: [ ^ 'SIGTERM' ].
	^ 'signal ' , signalNumber printString
]

{ #category : 'testing' }
StlInterrupt >> isResumable [
	^ true
]

{ #category : 'handling' }
StlInterrupt >> defaultAction [
	"Unhandled: nothing happens (the request goes on)."
	^ nil
]
