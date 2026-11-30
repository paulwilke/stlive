"
stlive changes watch [--interval MS]: stream new changes as JSON lines until interrupted (main::watch_changes).
Polls changes.list (since = the highest index seen, limit 200) every --interval ms (default 500) and prints each
change as its own line: compact JSON even with --pretty (emit(&c, false)), but --text still applies. An answer that
is not ok is printed (with --pretty), logged, and ends the watch with exit code 1. A Ctrl-C reaches the control
image as a cancel and ends the loop (the launcher exits 130, as the Rust CLI does on SIGINT). A launcher that is gone
without a cancel ends it too, within 100 ms (the interval is slept in short steps). The watch has no time limit: a
read timeout on the launcher's connection is not the end of its input (StlConnection>>nextInputByte).
"
Class {
	#name : 'StlCmdChangesWatch',
	#superclass : 'StlCmdChanges',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdChangesWatch class >> paths [
	^ #( 'changes watch' )
]

{ #category : 'running' }
StlCmdChangesWatch >> run [
	| interval |
	interval := (self u64Option: '--interval' label: '<INTERVAL>') ifNil: [ 500 ].
	args done.
	cli connection cancellableDo: [ self watchEvery: interval ]
]

{ #category : 'running' }
StlCmdChangesWatch >> watchEvery: interval [
	| seen |
	seen := 0.
	[ cli connection inputEnded ] whileFalse: [
		| response |
		response := cli call: 'changes.list' args: (self listArgsSince: seen) timeoutMs: 30000.
		(response isDictionary and: [ (response at: 'ok' ifAbsent: [ nil ]) == true ]) ifFalse: [
			cli emit: response.
			^ cli connection exit: 1 ].
		(self changesIn: response) do: [ :change |
			seen := seen max: (self indexOf: change ifNone: [ seen ]).
			self emitChange: change ].
		self sleep: interval ]
]

{ #category : 'running' }
StlCmdChangesWatch >> sleep: interval [
	"thread::sleep(interval), in steps of at most 100 ms: a launcher that is gone (killed without a cancel) ends the
	watch within 100 ms instead of after the whole interval (up to u64::MAX ms), so its connection does not linger."
	| left step |
	left := interval.
	[ left > 0 and: [ cli connection inputEnded not ] ] whileTrue: [
		step := left min: 100.
		(Delay forMilliseconds: step) wait.
		left := left - step ]
]

{ #category : 'running' }
StlCmdChangesWatch >> listArgsSince: seen [
	^ self dict
		at: 'since' put: seen;
		at: 'limit' put: 200;
		yourself
]

{ #category : 'running' }
StlCmdChangesWatch >> changesIn: aResponse [
	"r[result][changes] as an array, else none."
	| result changes |
	result := aResponse at: 'result' ifAbsent: [ nil ].
	result isDictionary ifFalse: [ ^ #() ].
	changes := result at: 'changes' ifAbsent: [ nil ].
	^ changes isArray ifTrue: [ changes ] ifFalse: [ #() ]
]

{ #category : 'running' }
StlCmdChangesWatch >> indexOf: aChange ifNone: aBlock [
	"c[index].as_u64()"
	| index |
	aChange isDictionary ifFalse: [ ^ aBlock value ].
	index := aChange at: 'index' ifAbsent: [ nil ].
	^ (index isInteger and: [ index >= 0 ]) ifTrue: [ index ] ifFalse: [ aBlock value ]
]

{ #category : 'running' }
StlCmdChangesWatch >> emitChange: aChange [
	"main::emit(&c, false): compact JSON (or --text); logged only when it has an `ok` key, like any emit."
	cli text
		ifTrue: [ cli write: aChange ]
		ifFalse: [ cli connection outLine: (StlJson bytes: aChange) ].
	(aChange isDictionary and: [ aChange includesKey: 'ok' ]) ifTrue: [
		cli logResponse: aChange exit: (cli exitCodeFor: aChange) ]
]
