"
The unit tests of the Rust CLI's src/save.rs (0.10.0), ported one by one (generated once by a script from the Rust
literals; now edited by hand). Same inputs, same expected strings: StlTonel must write what the Rust CLI wrote.
"
Class {
	#name : 'StlTonelTest',
	#superclass : 'TestCase',
	#instVars : [
		'tmp'
	],
	#package : 'StLiveControl-Tests'
}

{ #category : 'running' }
StlTonelTest >> setUp [
	super setUp.
	tmp := FileLocator temp asFileReference / ('stl-tonel-test-' , UUID new asString).
	(tmp / 'Pkg') ensureCreateDirectory
]

{ #category : 'running' }
StlTonelTest >> tearDown [
	tmp ensureDeleteAll.
	super tearDown
]

{ #category : 'helpers' }
StlTonelTest >> t: aString [
	"A string written with Rust's escapes \n and \t (and \\ for a backslash)."
	^ String streamContents: [ :s |
		| i |
		i := 1.
		[ i <= aString size ] whileTrue: [
			| c |
			c := aString at: i.
			(c = $\ and: [ i < aString size ])
				ifTrue: [
					| n |
					n := aString at: i + 1.
					s nextPut: (n = $n ifTrue: [ Character lf ] ifFalse: [ n = $t ifTrue: [ Character tab ] ifFalse: [ n = $r ifTrue: [ Character cr ] ifFalse: [ n ] ] ]).
					i := i + 2 ]
				ifFalse: [ s nextPut: c. i := i + 1 ] ] ]
]

{ #category : 'helpers' }
StlTonelTest >> j: aString [
	^ StlJson read: aString
]

{ #category : 'helpers' }
StlTonelTest >> saver [
	^ StlSave cli: nil cwd: tmp fullName dir: tmp fullName
]

{ #category : 'helpers' }
StlTonelTest >> path: aRelative [
	^ tmp fullName , '/' , aRelative
]

{ #category : 'helpers' }
StlTonelTest >> write: aRelative text: aString [
	(tmp resolveString: aRelative) binaryWriteStreamDo: [ :s | s nextPutAll: aString utf8Encoded ]
]

{ #category : 'helpers' }
StlTonelTest >> read: aRelative [
	^ (tmp resolveString: aRelative) binaryReadStreamDo: [ :s | s upToEnd utf8Decoded ]
]

{ #category : 'helpers' }
StlTonelTest >> exists: aRelative [
	^ (tmp resolveString: aRelative) exists
]

{ #category : 'helpers' }
StlTonelTest >> count: aPart in: aString [
	| n i |
	n := 0.
	i := 1.
	[ (i := aString findString: aPart startingAt: i) > 0 ] whileTrue: [ n := n + 1. i := i + aPart size ].
	^ n
]

{ #category : 'tests' }
StlTonelTest >> testParsesTraitClassSideHeaders [
	| ms |
	ms := StlTonel parseMethods: (self t: 'Trait {\n\t#name : ''TFoo'',\n\t#instVars : [\n\t\t''tv''\n\t],\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\nTFoo classSide >> make [\n\t^ self new\n]\n\n{ #category : ''x'' }\nTFoo >> hello [\n\t^ 1\n]\n').
	self assert: ms size equals: 2.
	self assert: (StlTonel splitHeader: ms first first) equals: #('TFoo' 'class').
	self assert: ms first second equals: 'make'.
	self assert: (StlTonel splitHeader: ms second first) equals: #('TFoo' 'instance').
	self assert: (StlTonel splitHeader: 'Foo class') equals: #('Foo' 'class')
]

{ #category : 'tests' }
StlTonelTest >> testSavesTraitMethodsIntoTheTraitFile [
	| p text |
	self write: 'Pkg/TFoo.trait.st' text: (self t: 'Trait {\n\t#name : ''TFoo'',\n\t#instVars : [\n\t\t''tv''\n\t],\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\nTFoo classSide >> make [\n\t^ self new\n]\n\n{ #category : ''x'' }\nTFoo >> hello [\n\t^ 1\n]\n').
	p := self saver plan: (self j: '[{"index":1,"kind":"method-compile","class_name":"TFoo","class_kind":"trait","class_package":"Pkg","package":"Pkg","side":"instance","selector":"hello","protocol":"x","new_source":"hello\n\t^ 2"},{"index":2,"kind":"method-compile","class_name":"TFoo","class_kind":"trait","class_package":"Pkg","package":"Pkg","side":"class","selector":"other","protocol":"x","new_source":"other\n\t^ 3"}]') package: 'Pkg' dryRun: false.
	self assert: p second asArray equals: #(1 2).
	text := self read: 'Pkg/TFoo.trait.st'.
	self assert: (text includesSubstring: (self t: 'TFoo >> hello [\n\t^ 2\n]')).
	self assert: (text includesSubstring: (self t: 'TFoo classSide >> other [\n\t^ 3\n]')).
	self deny: (self exists: 'Pkg/TFoo.class.st').
	"an old image sends no class_kind: the existing .trait.st file decides"
	self saver plan: (self j: '[{"index":3,"kind":"method-compile","class_name":"TFoo","class_package":"Pkg","package":"Pkg","side":"class","selector":"make","protocol":"x","new_source":"make\n\t^ self basicNew"}]') package: 'Pkg' dryRun: false.
	text := self read: 'Pkg/TFoo.trait.st'.
	self assert: (text includesSubstring: (self t: 'TFoo classSide >> make [\n\t^ self basicNew\n]')).
	self assert: (self count: ' >> make [' in: text) equals: 1
]

{ #category : 'tests' }
StlTonelTest >> testCreatesTraitDefinitionsAndClassesUsingTraits [
	self saver plan: (self j: '[{"index":1,"kind":"class-create","class_name":"TBar","class_kind":"trait","package":"Pkg","class_package":"Pkg","superclass":null,"instance_variables":["x"],"class_variables":[],"class_instance_variables":[]},{"index":2,"kind":"class-create","class_name":"Bar","class_kind":"class","package":"Pkg","class_package":"Pkg","superclass":"Object","traits":"TBar","class_traits":"TBar classTrait","instance_variables":["a"],"class_variables":[],"class_instance_variables":[]}]') package: 'Pkg' dryRun: false.
	self assert: (self read: 'Pkg/TBar.trait.st') equals: (self t: 'Trait {\n\t#name : ''TBar'',\n\t#instVars : [\n\t\t''x''\n\t],\n\t#package : ''Pkg''\n}\n').
	self assert: (self read: 'Pkg/Bar.class.st') equals: (self t: 'Class {\n\t#name : ''Bar'',\n\t#superclass : ''Object'',\n\t#traits : ''TBar'',\n\t#classTraits : ''TBar classTrait'',\n\t#instVars : [\n\t\t''a''\n\t],\n\t#package : ''Pkg''\n}\n')
]

{ #category : 'tests' }
StlTonelTest >> testPatchingVariablesKeepsTraitsAndCategoryLines [
	| out |
	out := StlTonel patchClassDefinition: (self t: '"\nA comment.\n"\nClass {\n\t#name : ''Bar'',\n\t#superclass : ''Object'',\n\t#traits : ''TBar'',\n\t#classTraits : ''TBar classTrait'',\n\t#instVars : [\n\t\t''a''\n\t],\n\t#category : ''Pkg'',\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\nBar >> one [\n\t^ 1\n]\n') with: (self j: '{"class_name":"Bar","instance_variables":["a","b"],"class_variables":["Registry"],"class_instance_variables":[]}') style: false package: 'Pkg'.
	self assert: out equals: (self t: '"\nA comment.\n"\nClass {\n\t#name : ''Bar'',\n\t#superclass : ''Object'',\n\t#traits : ''TBar'',\n\t#classTraits : ''TBar classTrait'',\n\t#instVars : [\n\t\t''a'',\n\t\t''b''\n\t],\n\t#classVars : [\n\t\t''Registry''\n\t],\n\t#category : ''Pkg'',\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\nBar >> one [\n\t^ 1\n]\n').
	self assert: (StlTonel patchClassDefinition: (self t: '"\nA comment.\n"\nClass {\n\t#name : ''Bar'',\n\t#superclass : ''Object'',\n\t#traits : ''TBar'',\n\t#classTraits : ''TBar classTrait'',\n\t#instVars : [\n\t\t''a''\n\t],\n\t#category : ''Pkg'',\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\nBar >> one [\n\t^ 1\n]\n') with: (self j: '{"class_name":"Bar","instance_variables":["a"],"class_variables":[],"class_instance_variables":[]}') style: false package: 'Pkg') isNil.
	out := StlTonel patchClassDefinition: (self t: 'Trait {\n\t#name : ''TFoo'',\n\t#instVars : [\n\t\t''tv''\n\t],\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\nTFoo classSide >> make [\n\t^ self new\n]\n\n{ #category : ''x'' }\nTFoo >> hello [\n\t^ 1\n]\n') with: (self j: '{"class_name":"TFoo","instance_variables":["tv","tw"],"class_variables":[],"class_instance_variables":[]}') style: false package: 'Pkg'.
	self assert: (out beginsWith: (self t: 'Trait {\n\t#name : ''TFoo'',\n\t#instVars : [\n\t\t''tv'',\n\t\t''tw''\n\t],\n\t#package : ''Pkg''\n}\n'))
]

{ #category : 'tests' }
StlTonelTest >> testAChangedSuperclassAndTraitCompositionAreWritten [
	| c out |
	c := (self j: '{"class_name":"Bar","superclass":"Model","traits":"TBar + TBaz","class_traits":"TBar classTrait + TBaz classTrait","instance_variables":["a"],"class_variables":[],"class_instance_variables":[]}').
	out := StlTonel patchClassDefinition: (self t: 'Class {\n\t#name : ''Bar'',\n\t#superclass : ''Object'',\n\t#instVars : [\n\t\t''a => ObservableSlot''\n\t],\n\t#category : ''Pkg'',\n\t#package : ''Pkg''\n}\n') with: c style: false package: 'Pkg'.
	self assert: out equals: (self t: 'Class {\n\t#name : ''Bar'',\n\t#superclass : ''Model'',\n\t#traits : ''TBar + TBaz'',\n\t#classTraits : ''TBar classTrait + TBaz classTrait'',\n\t#instVars : [\n\t\t''a => ObservableSlot''\n\t],\n\t#category : ''Pkg'',\n\t#package : ''Pkg''\n}\n').
	self assert: (StlTonel patchClassDefinition: out with: c style: false package: 'Pkg') isNil.
	self assert: (StlTonel patchClassDefinition: out with: (self j: '{"class_name":"Bar","superclass":"Object","traits":null,"class_traits":null,"instance_variables":["a"],"class_variables":[],"class_instance_variables":[]}') style: false package: 'Pkg') equals: (self t: 'Class {\n\t#name : ''Bar'',\n\t#superclass : ''Object'',\n\t#instVars : [\n\t\t''a => ObservableSlot''\n\t],\n\t#category : ''Pkg'',\n\t#package : ''Pkg''\n}\n').
	self assert: (StlTonel patchClassDefinition: (self t: 'Class {\n\t#name : #Bar,\n\t#superclass : #Object,\n\t#category : #Pkg\n}\n') with: (self j: '{"class_name":"Bar","superclass":"Model","traits":null,"class_traits":null,"instance_variables":[],"class_variables":[],"class_instance_variables":[]}') style: true package: 'Pkg')
		equals: (self t: 'Class {\n\t#name : #Bar,\n\t#superclass : #Model,\n\t#category : #Pkg\n}\n').
	self assert: (StlTonel patchClassDefinition: (self t: 'Class {\n\t#name : ''Bar'',\n\t#superclass : ''Object'',\n\t#traits : ''TBar'',\n\t#package : ''Pkg''\n}\n') with: (self j: '{"class_name":"Bar","superclass":"Object","traits":"TBar","class_traits":"TBar classTrait","instance_variables":[],"class_variables":[],"class_instance_variables":[]}') style: false package: 'Pkg') isNil
]

{ #category : 'tests' }
StlTonelTest >> testAMethodChangedOnBothSidesIsAConflict [
	| p |
	self assert: (StlTonel conflictBase: (self t: 'a\n\t^ 1') ours: (self t: 'a\n\t^ 2') theirs: (self t: 'a\r\n    ^ 1')) isNil.
	self assert: (StlTonel conflictBase: (self t: 'a\n\t^ 1') ours: (self t: 'a\n\t^ 2') theirs: (self t: 'a\n\t^ 2')) isNil.
	self assert: (StlTonel conflictBase: nil ours: (self t: 'a\n\t^ 2') theirs: nil) isNil.
	self assert: (StlTonel conflictBase: (self t: 'a\n\t^ 1') ours: nil theirs: nil) isNil.
	self assert: ((StlTonel conflictBase: (self t: 'a\n\t^ 1') ours: (self t: 'a\n\t^ 2') theirs: (self t: 'a\n\t^ 3')) includesSubstring: 'changed').
	self assert: ((StlTonel conflictBase: (self t: 'a\n\t^ 1') ours: (self t: 'a\n\t^ 2') theirs: nil) includesSubstring: 'removed').
	self assert: ((StlTonel conflictBase: nil ours: (self t: 'a\n\t^ 2') theirs: (self t: 'a\n\t^ 3')) includesSubstring: 'did not know').
	self assert: (StlTonel conflictBase: (self t: 'a\n\t^ 1') ours: nil theirs: (self t: 'a\n\t^ 3')) notNil.
	self write: 'Pkg/Foo.class.st' text: (self t: 'Class {\n\t#name : ''Foo'',\n\t#superclass : ''Object'',\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\nFoo >> one [\n\t^ 11\n]\n\n{ #category : ''x'' }\nFoo >> two [\n\t^ 2\n]\n').
	p := self saver plan: (self j: '[{"index":1,"kind":"method-compile","class_name":"Foo","class_kind":"class","class_package":"Pkg","package":"Pkg","side":"instance","selector":"one","protocol":"x","old_source":"one\n\t^ 1","new_source":"one\n\t^ 5"},{"index":2,"kind":"method-compile","class_name":"Foo","class_kind":"class","class_package":"Pkg","package":"Pkg","side":"instance","selector":"one","protocol":"x","old_source":"one\n\t^ 5","new_source":"one\n\t^ 6"},{"index":3,"kind":"method-compile","class_name":"Foo","class_kind":"class","class_package":"Pkg","package":"Pkg","side":"instance","selector":"two","protocol":"x","old_source":"two\n\t^ 2","new_source":"two\n\t^ 22"}]') package: 'Pkg' dryRun: true.
	self assert: p third size equals: 1.
	self assert: (p third first at: 'method') equals: 'Foo>>one'.
	self assert: (p third first at: 'file') equals: (self path: 'Pkg/Foo.class.st').
	self assert: (self read: 'Pkg/Foo.class.st') equals: (self t: 'Class {\n\t#name : ''Foo'',\n\t#superclass : ''Object'',\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\nFoo >> one [\n\t^ 11\n]\n\n{ #category : ''x'' }\nFoo >> two [\n\t^ 2\n]\n').
	p := self saver plan: (self j: '[{"index":1,"kind":"method-compile","class_name":"Foo","class_kind":"class","class_package":"Pkg","package":"Pkg","side":"instance","selector":"one","protocol":"x","old_source":"one\n\t^ 11","new_source":"one\n\t^ 6"}]') package: 'Pkg' dryRun: true.
	self assert: p third isEmpty
]

{ #category : 'tests' }
StlTonelTest >> testDriftComparesClassDefinitionsWhenTheImageSendsThem [
	| same other old |
	self write: 'Pkg/Foo.class.st' text: (self t: 'Class {\n\t#name : ''Foo'',\n\t#superclass : ''Object'',\n\t#instVars : [\n\t\t''a''\n\t],\n\t#package : ''Pkg''\n}\n').
	same := self saver drift: (self j: '{"classes":["Foo"],"traits":[],"methods":[],"definitions":[{"name":"Foo","kind":"class","superclass":"Object","traits":null,"class_traits":null,"instance_variables":["a"],"class_variables":[],"class_instance_variables":[]}]}') package: 'Pkg'.
	self assert: (same at: 'ok').
	self assert: (same at: 'compared') size equals: 3.
	other := self saver drift: (self j: '{"classes":["Foo"],"traits":[],"methods":[],"definitions":[{"name":"Foo","kind":"class","superclass":"Model","traits":null,"class_traits":null,"instance_variables":["a","b"],"class_variables":[],"class_instance_variables":[]}]}') package: 'Pkg'.
	self deny: (other at: 'ok').
	self assert: (StlJson string: (other at: 'definitions_different')) equals: (self t: '[{"class":"Foo","field":"superclass","image":"Model","files":"Object"},{"class":"Foo","field":"instance_variables","image":"a b","files":"a"}]').
	old := self saver drift: (self j: '{"classes":["Foo"],"traits":[],"methods":[]}') package: 'Pkg'.
	self assert: (old at: 'ok').
	self assert: (old at: 'compared') size equals: 2
]

{ #category : 'tests' }
StlTonelTest >> testClassCommentChangesReplaceTheLeadingCommentBlock [
	| out quoted |
	out := StlTonel patchClassDefinition: (self t: '"\nOld comment.\n"\nClass {\n\t#name : ''Bar'',\n\t#superclass : ''Object'',\n\t#instVars : [\n\t\t''a''\n\t],\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\nBar >> one [\n\t^ 1\n]\n') with: (self j: '{"class_name":"Bar","instance_variables":["a"],"class_variables":[],"class_instance_variables":[],"comment":"New comment."}') style: false package: 'Pkg'.
	self assert: out equals: (self t: '"\nNew comment.\n"\nClass {\n\t#name : ''Bar'',\n\t#superclass : ''Object'',\n\t#instVars : [\n\t\t''a''\n\t],\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\nBar >> one [\n\t^ 1\n]\n').
	self assert: (StlTonel patchClassDefinition: (self t: '"\nOld comment.\n"\nClass {\n\t#name : ''Bar'',\n\t#superclass : ''Object'',\n\t#instVars : [\n\t\t''a''\n\t],\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\nBar >> one [\n\t^ 1\n]\n') with: (self j: '{"class_name":"Bar","instance_variables":["a"],"class_variables":[],"class_instance_variables":[],"comment":"Old comment.\r\n"}') style: false package: 'Pkg') isNil.
	self assert: (StlTonel patchClassDefinition: (self t: '"\nOld comment.\n"\nClass {\n\t#name : ''Bar'',\n\t#superclass : ''Object'',\n\t#instVars : [\n\t\t''a''\n\t],\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\nBar >> one [\n\t^ 1\n]\n') with: (self j: '{"class_name":"Bar","instance_variables":["a"],"class_variables":[],"class_instance_variables":[],"comment":null}') style: false package: 'Pkg') isNil.
	out := StlTonel patchClassDefinition: (self t: '"\nOld comment.\n"\nClass {\n\t#name : ''Bar'',\n\t#superclass : ''Object'',\n\t#instVars : [\n\t\t''a''\n\t],\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\nBar >> one [\n\t^ 1\n]\n') with: (self j: '{"class_name":"Bar","instance_variables":["a"],"class_variables":[],"class_instance_variables":[],"comment":""}') style: false package: 'Pkg'.
	self assert: out equals: (self t: 'Class {\n\t#name : ''Bar'',\n\t#superclass : ''Object'',\n\t#instVars : [\n\t\t''a''\n\t],\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\nBar >> one [\n\t^ 1\n]\n').
	out := StlTonel patchClassDefinition: (self t: 'Class {\n\t#name : ''Bar'',\n\t#superclass : ''Object'',\n\t#instVars : [\n\t\t''a''\n\t],\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\nBar >> one [\n\t^ 1\n]\n') with: (self j: '{"class_name":"Bar","instance_variables":["a"],"class_variables":[],"class_instance_variables":[],"comment":"A comment."}') style: false package: 'Pkg'.
	self assert: out equals: (self t: '"\nA comment.\n"\nClass {\n\t#name : ''Bar'',\n\t#superclass : ''Object'',\n\t#instVars : [\n\t\t''a''\n\t],\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\nBar >> one [\n\t^ 1\n]\n').
	quoted := StlTonel patchClassDefinition: (self t: '"\nOld comment.\n"\nClass {\n\t#name : ''Bar'',\n\t#superclass : ''Object'',\n\t#instVars : [\n\t\t''a''\n\t],\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\nBar >> one [\n\t^ 1\n]\n') with: (self j: '{"class_name":"Bar","instance_variables":["a"],"class_variables":[],"class_instance_variables":[],"comment":"Say \"hi\"."}') style: false package: 'Pkg'.
	self assert: (quoted beginsWith: (self t: '"\nSay ""hi"".\n"\nClass {')).
	self assert: (StlTonel patchClassDefinition: quoted with: (self j: '{"class_name":"Bar","instance_variables":["a"],"class_variables":[],"class_instance_variables":[],"comment":"Say \"hi\"."}') style: false package: 'Pkg') isNil
]

{ #category : 'tests' }
StlTonelTest >> testSavingAChangedClassCommentPatchesTheExistingFile [
	| p |
	self write: 'Pkg/Bar.class.st' text: (self t: '"\nOld.\n"\nClass {\n\t#name : ''Bar'',\n\t#superclass : ''Object'',\n\t#instVars : [\n\t\t''a''\n\t],\n\t#package : ''Pkg''\n}\n').
	p := self saver plan: (self j: '[{"index":1,"kind":"class-create","class_name":"Bar","class_kind":"class","package":"Pkg","class_package":"Pkg","superclass":"Object","instance_variables":["a"],"class_variables":[],"class_instance_variables":[],"comment":"New \"text\"."}]') package: 'Pkg' dryRun: false.
	self assert: p second asArray equals: #(1).
	self assert: (self read: 'Pkg/Bar.class.st') equals: (self t: '"\nNew ""text"".\n"\nClass {\n\t#name : ''Bar'',\n\t#superclass : ''Object'',\n\t#instVars : [\n\t\t''a''\n\t],\n\t#package : ''Pkg''\n}\n')
]

{ #category : 'tests' }
StlTonelTest >> testDriftComparesTraitsAndTheirClassSide [
	| r |
	self write: 'Pkg/TFoo.trait.st' text: (self t: 'Trait {\n\t#name : ''TFoo'',\n\t#instVars : [\n\t\t''tv''\n\t],\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\nTFoo classSide >> make [\n\t^ self new\n]\n\n{ #category : ''x'' }\nTFoo >> hello [\n\t^ 1\n]\n').
	self write: 'Pkg/Bar.class.st' text: (self t: 'Class {\n\t#name : ''Bar'',\n\t#superclass : ''Object'',\n\t#traits : ''TFoo'',\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\nBar >> own [\n\t^ 1\n]\n').
	r := self saver drift: (self j: '{"classes":["Bar"],"traits":["TFoo"],"methods":[{"class":"TFoo","side":"class","selector":"make","source":"make\n\t^ self new"},{"class":"TFoo","side":"instance","selector":"hello","source":"hello\n\t^ 1"},{"class":"Bar","side":"instance","selector":"own","source":"own\n\t^ 1"}]}') package: 'Pkg'.
	self assert: (r at: 'ok').
	self assert: ((self saver drift: (self j: '{"classes":["Bar","TFoo"],"methods":[{"class":"TFoo","side":"class","selector":"make","source":"make\n\t^ self new"},{"class":"TFoo","side":"instance","selector":"hello","source":"hello\n\t^ 1"},{"class":"Bar","side":"instance","selector":"own","source":"own\n\t^ 1"}]}') package: 'Pkg') at: 'ok').
	r := self saver drift: (self j: '{"classes":["Bar"],"traits":["TFoo"],"methods":[{"class":"TFoo","side":"class","selector":"make","source":"make\n\t^ self new"},{"class":"TFoo","side":"instance","selector":"hello","source":"hello\n\t^ 1"},{"class":"Bar","side":"instance","selector":"own","source":"own\n\t^ 1"},{"class":"Bar","side":"instance","selector":"hello","source":"hello\n\t^ 1"}]}') package: 'Pkg'.
	self assert: (r at: 'missing_in_files') asArray equals: #('Bar>>hello')
]

{ #category : 'tests' }
StlTonelTest >> testHeaderLineBodiesParseLikeTheImageCanonicalSource [
	| ms standard |
	ms := StlTonel parseMethods: (self t: '{ #category : ''x'' }\nDemoA >> one [ ^ 1\n]\n\n{ #category : ''x'' }\nDemoA >> add: x [ ^ x + 1\n]\n\n{ #category : ''x'' }\nDemoA >> at: i put: v [ ^ v\n]\n\n{ #category : ''x'' }\nDemoA >> + other [ ^ other\n]\n\n{ #category : ''x'' }\nDemoA >> three [ ^ [ 3 ] value\n]\n\n{ #category : ''baselines'' }\nBaselineOfDemo >> baseline: spec [ <baseline>\n\tspec for: #common do: [\n\t\tspec package: ''Demo'' ]\n]\n').
	self assert: (ms collect: [ :m | Array with: m second with: m third ]) asArray equals: {{(self t: 'one'). (self t: 'one\n\t^ 1')}. {(self t: 'add:'). (self t: 'add: x\n\t^ x + 1')}. {(self t: 'at:put:'). (self t: 'at: i put: v\n\t^ v')}. {(self t: '+'). (self t: '+ other\n\t^ other')}. {(self t: 'three'). (self t: 'three\n\t^ [ 3 ] value')}. {(self t: 'baseline:'). (self t: 'baseline: spec\n\t<baseline>\n\tspec for: #common do: [\n\t\tspec package: ''Demo'' ]')}}.
	self assert: (ms at: 5) first equals: 'DemoA'.
	self assert: (ms at: 6) first equals: 'BaselineOfDemo'.
	standard := (self t: '{ #category : ''baselines'' }\nBaselineOfDemo >> baseline: spec [\n\t<baseline>\n\tspec for: #common do: [\n\t\tspec package: ''Demo'' ]\n]\n').
	self assert: (StlTonel parseMethods: standard) first third equals: (self t: 'baseline: spec\n\t<baseline>\n\tspec for: #common do: [\n\t\tspec package: ''Demo'' ]').
	self assert: ((StlTonel methodBlocks: (self t: '{ #category : ''x'' }\nDemoA >> one [ ^ 1\n]\n\n{ #category : ''x'' }\nDemoA >> add: x [ ^ x + 1\n]\n\n{ #category : ''x'' }\nDemoA >> at: i put: v [ ^ v\n]\n\n{ #category : ''x'' }\nDemoA >> + other [ ^ other\n]\n\n{ #category : ''x'' }\nDemoA >> three [ ^ [ 3 ] value\n]\n\n{ #category : ''baselines'' }\nBaselineOfDemo >> baseline: spec [ <baseline>\n\tspec for: #common do: [\n\t\tspec package: ''Demo'' ]\n]\n')) collect: [ :b | b fourth ]) asArray equals: #('one' 'add:' 'at:put:' '+' 'three' 'baseline:')
]

{ #category : 'tests' }
StlTonelTest >> testDriftIsCleanForHeaderLineBodies [
	| r |
	self write: 'Pkg/BaselineOfDemo.class.st' text: (self t: 'Class {\n\t#name : ''BaselineOfDemo'',\n\t#superclass : ''Object'',\n\t#package : ''Pkg''\n}\n\n{ #category : ''baselines'' }\nBaselineOfDemo >> baseline: spec [ <baseline>\n\tspec for: #common do: [\n\t\tspec package: ''Demo'' ]\n]\n\n{ #category : ''x'' }\nBaselineOfDemo >> one [ ^ 1\n]\n').
	r := self saver drift: (self j: '{"classes":["BaselineOfDemo"],"methods":[{"class":"BaselineOfDemo","side":"instance","selector":"baseline:","source":"baseline: spec\n\t<baseline>\n\tspec for: #common do: [\n\t\tspec package: ''Demo'' ]"},{"class":"BaselineOfDemo","side":"instance","selector":"one","source":"one\n\t^ 1"}]}') package: 'Pkg'.
	self assert: (r at: 'ok').
	self assert: (r at: 'missing_in_files') isEmpty.
	self assert: (r at: 'different') isEmpty.
	self assert: ((self saver drift: (self j: '{"classes":["BaselineOfDemo"],"methods":[{"class":"BaselineOfDemo","side":"instance","selector":"baseline:","source":"baseline: spec\n\t<baseline>\n\tspec for: #common do: [\n\t\tspec package: ''Demo'' ]"},{"class":"BaselineOfDemo","side":"instance","selector":"one","source":"one\n\t^ 2"}]}') package: 'Pkg') at: 'different') asArray equals: #('BaselineOfDemo>>one')
]

{ #category : 'tests' }
StlTonelTest >> testSavingReplacesHeaderLineMethodsInPlace [
	| p text |
	self write: 'Pkg/DemoA.class.st' text: (self t: '{ #category : ''x'' }\nDemoA >> add: x [ ^ x + 1\n]\n\n{ #category : ''baselines'' }\nDemoA >> baseline: spec [ <baseline>\n\tspec for: #common do: [\n\t\tspec package: ''Demo'' ]\n]\n').
	p := self saver plan: (self j: '[{"index":1,"kind":"method-compile","class_name":"DemoA","class_package":"Pkg","package":"Pkg","side":"instance","selector":"add:","protocol":"x","new_source":"add: x\n\t^ x + 2"},{"index":2,"kind":"method-compile","class_name":"DemoA","class_package":"Pkg","package":"Pkg","side":"instance","selector":"baseline:","protocol":"baselines","new_source":"baseline: spec\n\t<baseline>\n\tspec for: #common do: [\n\t\tspec package: ''Other'' ]"}]') package: 'Pkg' dryRun: false.
	self assert: (p first first at: 'added') isEmpty.
	self assert: (p first first at: 'replaced') asArray equals: #('DemoA>>add:' 'DemoA>>baseline:').
	text := self read: 'Pkg/DemoA.class.st'.
	self assert: text equals: (self t: '{ #category : ''x'' }\nDemoA >> add: x [\n\t^ x + 2\n]\n\n{ #category : ''baselines'' }\nDemoA >> baseline: spec [\n\t<baseline>\n\tspec for: #common do: [\n\t\tspec package: ''Other'' ]\n]\n').
	self assert: (self count: ' >> baseline:' in: text) equals: 1
]

{ #category : 'tests' }
StlTonelTest >> testOneLineMethodsParseLikeTheImageCanonicalSource [
	| ms |
	ms := StlTonel parseMethods: (self t: '{ #category : ''x'' }\nDemoB >> one [ ^ 1 ]\n\n{ #category : ''x'' }\nDemoB >> add: x [ ^ x + 1 ]\n\n{ #category : ''x'' }\nDemoB >> + other [ ^ other ]\n\n{ #category : ''x'' }\nDemoB >> nested [ ^ #(1 2) collect: [ :e | e ] ]\n\n{ #category : ''x'' }\nDemoB >> three [ ^ [ 3 ] value ]\n').
	self assert: (ms collect: [ :m | Array with: m second with: m third ]) asArray equals: {{(self t: 'one'). (self t: 'one\n\t^ 1')}. {(self t: 'add:'). (self t: 'add: x\n\t^ x + 1')}. {(self t: '+'). (self t: '+ other\n\t^ other')}. {(self t: 'nested'). (self t: 'nested\n\t^ #(1 2) collect: [ :e | e ]')}. {(self t: 'three'). (self t: 'three\n\t^ [ 3 ] value')}}.
	self assert: (StlTonel parseMethods: (self t: '{ #category : ''x'' }\nDemoB >> x [ ^ #(1 2) collect: [ :e | e ]\n\t+ 1\n]\n')) first third equals: (self t: 'x\n\t^ #(1 2) collect: [ :e | e ]\n\t+ 1').
	self assert: ((StlTonel parseMethods: (self t: '{ #category : ''x'' }\nDemoB >> one [ ^ 1 ]\n\n\n{ #category : ''x'' }\nDemoB >> two [ ^ 2 ]\n')) collect: [ :m | m third ]) asArray equals: {(self t: 'one\n\t^ 1'). (self t: 'two\n\t^ 2')}
]

{ #category : 'tests' }
StlTonelTest >> testDriftIsCleanForOneLineMethods [
	| r |
	self write: 'Pkg/DemoB.class.st' text: (self t: 'Class {\n\t#name : ''DemoB'',\n\t#superclass : ''Object'',\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\nDemoB >> one [ ^ 1 ]\n\n{ #category : ''x'' }\nDemoB >> add: x [ ^ x + 1 ]\n\n{ #category : ''x'' }\nDemoB >> + other [ ^ other ]\n\n{ #category : ''x'' }\nDemoB >> nested [ ^ #(1 2) collect: [ :e | e ] ]\n\n{ #category : ''x'' }\nDemoB >> three [ ^ [ 3 ] value ]\n').
	r := self saver drift: (self j: '{"classes":["DemoB"],"methods":[{"class":"DemoB","side":"instance","selector":"one","source":"one\n\t^ 1"},{"class":"DemoB","side":"instance","selector":"add:","source":"add: x\n\t^ x + 1"},{"class":"DemoB","side":"instance","selector":"+","source":"+ other\n\t^ other"},{"class":"DemoB","side":"instance","selector":"nested","source":"nested\n\t^ #(1 2) collect: [ :e | e ]"},{"class":"DemoB","side":"instance","selector":"three","source":"three\n\t^ [ 3 ] value"}]}') package: 'Pkg'.
	self assert: (r at: 'ok').
	self assert: (r at: 'methods_in_files') equals: 5.
	self assert: ((self saver drift: (self j: '{"classes":["DemoB"],"methods":[{"class":"DemoB","side":"instance","selector":"one","source":"one\n\t^ 2"},{"class":"DemoB","side":"instance","selector":"add:","source":"add: x\n\t^ x + 1"},{"class":"DemoB","side":"instance","selector":"+","source":"+ other\n\t^ other"},{"class":"DemoB","side":"instance","selector":"nested","source":"nested\n\t^ #(1 2) collect: [ :e | e ]"},{"class":"DemoB","side":"instance","selector":"three","source":"three\n\t^ [ 3 ] value"}]}') package: 'Pkg') at: 'different') asArray equals: #('DemoB>>one').
	self write: 'Pkg/DemoB.class.st' text: (self t: 'Class {\n\t#name : ''DemoB'',\n\t#superclass : ''Object'',\n\t#package : ''Pkg''\n}\n\n{ #category : ''x'' }\n\n{ #category : ''x'' }\nDemoB >> add: x [ ^ x + 1 ]\n\n{ #category : ''x'' }\nDemoB >> + other [ ^ other ]\n\n{ #category : ''x'' }\nDemoB >> nested [ ^ #(1 2) collect: [ :e | e ] ]\n\n{ #category : ''x'' }\nDemoB >> three [ ^ [ 3 ] value ]\n').
	self assert: ((self saver drift: (self j: '{"classes":["DemoB"],"methods":[{"class":"DemoB","side":"instance","selector":"one","source":"one\n\t^ 1"},{"class":"DemoB","side":"instance","selector":"add:","source":"add: x\n\t^ x + 1"},{"class":"DemoB","side":"instance","selector":"+","source":"+ other\n\t^ other"},{"class":"DemoB","side":"instance","selector":"nested","source":"nested\n\t^ #(1 2) collect: [ :e | e ]"},{"class":"DemoB","side":"instance","selector":"three","source":"three\n\t^ [ 3 ] value"}]}') package: 'Pkg') at: 'missing_in_files') asArray equals: #('DemoB>>one')
]

{ #category : 'tests' }
StlTonelTest >> testSavingReplacesOneLineMethodsInPlace [
	| p |
	self write: 'Pkg/DemoB.class.st' text: (self t: '{ #category : ''x'' }\nDemoB >> one [ ^ 1 ]\n\n{ #category : ''x'' }\nDemoB >> add: x [ ^ x + 1 ]\n\n{ #category : ''x'' }\nDemoB >> + other [ ^ other ]\n\n{ #category : ''x'' }\nDemoB >> nested [ ^ #(1 2) collect: [ :e | e ] ]\n\n{ #category : ''x'' }\nDemoB >> three [ ^ [ 3 ] value ]\n').
	p := self saver plan: (self j: '[{"index":1,"kind":"method-compile","class_name":"DemoB","class_package":"Pkg","package":"Pkg","side":"instance","selector":"one","protocol":"x","new_source":"one\n\t^ 2"},{"index":2,"kind":"method-remove","class_name":"DemoB","class_package":"Pkg","package":"Pkg","side":"instance","selector":"nested"}]') package: 'Pkg' dryRun: false.
	self assert: (p first first at: 'replaced') asArray equals: #('DemoB>>one').
	self assert: (p first first at: 'removed') asArray equals: #('DemoB>>nested').
	self assert: (self read: 'Pkg/DemoB.class.st') equals: (self t: '{ #category : ''x'' }\nDemoB >> one [\n\t^ 2\n]\n\n{ #category : ''x'' }\nDemoB >> add: x [ ^ x + 1 ]\n\n{ #category : ''x'' }\nDemoB >> + other [ ^ other ]\n\n{ #category : ''x'' }\nDemoB >> three [ ^ [ 3 ] value ]\n').
	self assert: ((self saver drift: (self j: '{"classes":["DemoB"],"methods":[{"class":"DemoB","side":"instance","selector":"one","source":"one\n\t^ 2"},{"class":"DemoB","side":"instance","selector":"add:","source":"add: x\n\t^ x + 1"},{"class":"DemoB","side":"instance","selector":"+","source":"+ other\n\t^ other"},{"class":"DemoB","side":"instance","selector":"three","source":"three\n\t^ [ 3 ] value"}]}') package: 'Pkg') at: 'ok')
]
