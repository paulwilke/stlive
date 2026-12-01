"
The `changes` commands (main.rs ChangesCmd): list, show, watch. This abstract class holds what they share: their
numbers are clap u64 values, read the way clap reads them (StlArgs>>integer: is stricter and more lenient at once:
it rejects '+5' and accepts a number above u64::MAX or an option given twice, all of which clap decides otherwise).
"
Class {
	#name : 'StlCmdChanges',
	#superclass : 'StlCommand',
	#package : 'StLiveControl'
}

{ #category : 'parsing' }
StlCmdChanges class >> u64: aString for: aLabel [
	"u64::from_str as clap's value parser uses it: an optional '+', then decimal digits, at most u64::MAX."
	| digits value |
	digits := (aString beginsWith: '+') ifTrue: [ aString allButFirst ] ifFalse: [ aString ].
	(digits notEmpty and: [ digits allSatisfy: [ :c | c between: $0 and: $9 ] ])
		ifFalse: [ StlError usage: 'invalid value ''' , aString , ''' for ''' , aLabel , ''': invalid digit found in string' ].
	value := digits asInteger.
	value > 18446744073709551615 ifTrue: [
		StlError usage: 'invalid value ''' , aString , ''' for ''' , aLabel , ''': number too large to fit in target type' ].
	^ value
]

{ #category : 'parsing' }
StlCmdChanges >> u64Option: aName label: aLabel [
	"A clap Option<u64>: nil when absent; given twice is a usage error."
	| values |
	values := args options: aName.
	values size > 1 ifTrue: [ StlError usage: 'the argument ''' , aName , ' ' , aLabel , ''' cannot be used multiple times' ].
	^ values ifEmpty: [ nil ] ifNotEmpty: [ self class u64: values first for: aName , ' ' , aLabel ]
]
