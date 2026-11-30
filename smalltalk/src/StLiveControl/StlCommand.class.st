"
One stlive command (Rust: a variant of `Cmd` and its branch in main()). Subclasses declare the words that name them
on the class side (`paths`, e.g. #('obj show')); StlCli finds the class by the longest match. The help texts are
StlHelp's.

A subclass implements either
	request    - answers command -> args (an OrderedDictionary) for the common case of main.rs: one request to the
	             work image, its answer printed; `timeoutMs` is the read timeout (Rust: timeout_ms + 15 s, default 30 s)
	run        - anything else (start, stop, test run --fresh, ...)

Inside, `args` (an StlArgs) holds the words after the command name, and `cli` (StlCli) offers the work image
(call:args:timeoutMs:, forward:args:timeoutMs:), output (emit:, finish:, finish:exit:), the launcher's environment,
stdin and working directory. Errors are signalled as StlError (code, message, exit code, extra fields).
"
Class {
	#name : 'StlCommand',
	#superclass : 'Object',
	#instVars : [
		'cli',
		'path',
		'args'
	],
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCommand class >> paths [
	"The command words, e.g. #('debug frames'). Several for an alias (#('instances' 'list'))."
	^ #()
]

{ #category : 'registry' }
StlCommand class >> sortKey [
	^ self paths ifEmpty: [ '' ] ifNotEmpty: [ :p | p first ]
]

{ #category : 'registry' }
StlCommand class >> lookup: words [
	"The command class for a command line and the number of words naming it (class -> n), or nil."
	| best bestSize |
	best := nil.
	bestSize := 0.
	self allSubclasses do: [ :cls |
		cls paths do: [ :p |
			| w |
			w := p substrings: ' '.
			(w size > bestSize and: [ w size <= words size and: [ (words first: w size) asArray = w asArray ] ]) ifTrue: [
				best := cls.
				bestSize := w size ] ] ].
	^ best ifNil: [ nil ] ifNotNil: [ best -> bestSize ]
]

{ #category : 'initialization' }
StlCommand >> setCli: aCli path: words args: anStlArgs [
	cli := aCli.
	path := words.
	args := anStlArgs
]

{ #category : 'accessing' }
StlCommand >> cli [
	^ cli
]

{ #category : 'accessing' }
StlCommand >> args [
	^ args
]

{ #category : 'accessing' }
StlCommand >> logLabel [
	"main::label_of: the command words joined by '.', e.g. 'image.export' (an alias logs under its first path)."
	^ '.' join: (self class paths first substrings: ' ')
]

{ #category : 'running' }
StlCommand >> request [
	"cmd -> args for a single protocol request, or nil when the command does more than that."
	^ nil
]

{ #category : 'running' }
StlCommand >> timeoutMs [
	"main.rs: Duration::from_millis(timeout_ms.unwrap_or(30_000) + 15_000)."
	^ 30000 + 15000
]

{ #category : 'running' }
StlCommand >> run [
	| r |
	r := self request ifNil: [ ^ self subclassResponsibility ].
	^ cli forward: r key args: r value timeoutMs: self timeoutMs
]

{ #category : 'helpers' }
StlCommand >> dict [
	^ OrderedDictionary new
]

{ #category : 'helpers' }
StlCommand >> put: aKey value: aValueOrNil in: aDictionary [
	"main::opt: only when present."
	aValueOrNil ifNotNil: [ aDictionary at: aKey put: aValueOrNil ]
]
