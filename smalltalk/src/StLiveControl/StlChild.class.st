"
A child process started by StlProcess>>start:env:cwd:output: whose exit status is waited for (a shell in the
background waits for it and writes the status to a file).

The child is a process-group leader (when perl is there, see StlProcess). `kill` is Rust's Child::kill (SIGKILL to
the child, after a timeout); `cancel` is what the terminal's Ctrl-C does to Rust's children (SIGINT to the group),
for a cancelled request. Neither signals once the waiting shell has reaped the child: its pid may be reused then.
"
Class {
	#name : 'StlChild',
	#superclass : 'Object',
	#instVars : [
		'pid',
		'statusFile',
		'pidFile'
	],
	#package : 'StLiveControl'
}

{ #category : 'instance creation' }
StlChild class >> pid: aPid statusFile: aStatusFile pidFile: aPidFile [
	^ self new setPid: aPid statusFile: aStatusFile pidFile: aPidFile
]

{ #category : 'initialization' }
StlChild >> setPid: aPid statusFile: aStatusFile pidFile: aPidFile [
	pid := aPid.
	statusFile := aStatusFile.
	pidFile := aPidFile
]

{ #category : 'accessing' }
StlChild >> pid [
	^ pid
]

{ #category : 'testing' }
StlChild >> isDone [
	^ statusFile exists
]

{ #category : 'testing' }
StlChild >> isReaped [
	"The waiting shell has collected the child (its pid is free again)."
	^ self doneFile exists or: [ statusFile exists ]
]

{ #category : 'private' }
StlChild >> doneFile [
	^ statusFile withExtension: 'done'
]

{ #category : 'private' }
StlChild >> cancelFile [
	^ statusFile withExtension: 'cancel'
]

{ #category : 'waiting' }
StlChild >> waitMs: ms [
	"true when the child ended within ms milliseconds."
	^ StlProcess waitFor: statusFile timeoutMs: ms
]

{ #category : 'accessing' }
StlChild >> exitCode [
	"The exit status as the shell reports it (128+n for a signal), or nil while it runs."
	^ self isDone ifTrue: [ StlProcess readInteger: statusFile ] ifFalse: [ nil ]
]

{ #category : 'accessing' }
StlChild >> exitCodeAndCleanUp [
	| code |
	code := self exitCode.
	self cleanUp.
	^ code
]

{ #category : 'stopping' }
StlChild >> kill [
	"Child::kill: SIGKILL to the child itself, unless it has been reaped already."
	self isReaped ifFalse: [ StlPosix killHard: pid ]
]

{ #category : 'stopping' }
StlChild >> cancel [
	"The request was cancelled (Ctrl-C in the launcher's terminal): SIGINT to the child's process group, as the
	terminal sends it to the Rust CLI's children; the waiting shell removes the files when the child has ended."
	[ (pid isInteger and: [ pid > 0 ]) ifFalse: [ ^ self cleanUp ].
	StlFiles writeText: '' to: self cancelFile.
	self isDone
		ifTrue: [ self cleanUp ]
		ifFalse: [ self isReaped ifFalse: [
			(StlPosix kill: pid negated signal: 2) = 0 ifFalse: [ StlPosix kill: pid signal: 2 ] ] ] ]
		on: Error do: [ :e | nil ]
]

{ #category : 'stopping' }
StlChild >> abandon [
	"Nobody waits for the child any more (it runs on): the waiting shell removes the files when it has ended."
	[ StlFiles writeText: '' to: self cancelFile.
	self isDone ifTrue: [ self cleanUp ] ] on: Error do: [ :e | nil ]
]

{ #category : 'stopping' }
StlChild >> cleanUp [
	pidFile ensureDelete.
	statusFile ensureDelete.
	self doneFile ensureDelete.
	self cancelFile ensureDelete
]
