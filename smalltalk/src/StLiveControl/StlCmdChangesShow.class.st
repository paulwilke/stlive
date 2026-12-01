"
stlive changes show INDEX: one recorded change (main.rs, ChangesCmd::Show). Before printing, main::add_diff adds
`diff` to the result: a unified diff of old_source and new_source (line ends normalised to LF; StlUnifiedDiff, the
port of the similar crate), or '(new method)' when there is no old source. Like Rust, it indexes the answer's
`result` for writing, so an answer without one (an error) gets `result: null` appended.
"
Class {
	#name : 'StlCmdChangesShow',
	#superclass : 'StlCmdChanges',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdChangesShow class >> paths [
	^ #( 'changes show' )
]

{ #category : 'diff' }
StlCmdChangesShow class >> addDiffTo: aResponse [
	"main::add_diff. Indexing result for writing (serde's IndexMut) makes a null answer an object with result null."
	| r old new |
	aResponse ifNil: [ ^ OrderedDictionary new at: 'result' put: nil; yourself ].
	aResponse isDictionary ifFalse: [ ^ aResponse ].
	r := aResponse at: 'result' ifAbsentPut: [ nil ].
	r isDictionary ifFalse: [ ^ aResponse ].
	old := r at: 'old_source' ifAbsent: [ nil ].
	new := r at: 'new_source' ifAbsent: [ nil ].
	(old isString and: [ new isString ]) ifTrue: [
		r at: 'diff' put: (StlUnifiedDiff stliveDiffOld: (self normalizeLineEnds: old) new: (self normalizeLineEnds: new)).
		^ aResponse ].
	(old isNil and: [ new isString ]) ifTrue: [ r at: 'diff' put: '(new method)' ].
	^ aResponse
]

{ #category : 'diff' }
StlCmdChangesShow class >> normalizeLineEnds: aString [
	"s.replace(CRLF, LF).replace(CR, LF)"
	^ (aString copyReplaceAll: String crlf with: String lf) copyReplaceAll: String cr with: String lf
]

{ #category : 'running' }
StlCmdChangesShow >> run [
	| m response |
	m := self dict.
	m at: 'index' put: (self class u64: (args required: 'INDEX') for: '<INDEX>').
	args done.
	cli logAs: 'changes.show' summary: (StlCli summarize: 'changes.show' args: m).
	response := cli connection cancellableDo: [ cli call: 'changes.show' args: m timeoutMs: self timeoutMs ].
	cli finish: (self class addDiffTo: response)
]
