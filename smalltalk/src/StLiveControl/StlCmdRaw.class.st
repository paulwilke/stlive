"
stlive raw CMD key=value ...: send a raw protocol command. A value is read as JSON when it is valid JSON, else
taken as a string (main::parse_kv, serde_json::from_str: StlJson readStrict:); words without '=' are ignored, as in
Rust. main.rs adds the diff to every changes.show answer, so `raw changes.show` gets it too.
"
Class {
	#name : 'StlCmdRaw',
	#superclass : 'StlCommand',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdRaw class >> paths [
	^ #( 'raw' )
]

{ #category : 'running' }
StlCmdRaw >> request [
	| cmd m |
	cmd := args required: 'CMD'.
	m := self dict.
	args rest do: [ :kv |
		| i |
		i := kv indexOf: $=.
		i > 0 ifTrue: [
			| v |
			v := kv allButFirst: i.
			m at: (kv first: i - 1) put: ([ StlJson readStrict: v ] on: Error do: [ :e | v ]) ] ].
	^ cmd -> m
]

{ #category : 'running' }
StlCmdRaw >> run [
	| r response |
	r := self request.
	r key = 'changes.show' ifFalse: [ ^ cli forward: r key args: r value timeoutMs: self timeoutMs ].
	cli logAs: r key summary: (StlCli summarize: r key args: r value).
	response := cli connection cancellableDo: [ cli call: r key args: r value timeoutMs: self timeoutMs ].
	cli finish: (StlCmdChangesShow addDiffTo: response)
]
