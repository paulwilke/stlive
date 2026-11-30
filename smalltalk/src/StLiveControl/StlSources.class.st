"
The StLive server sources a work image loads (fileNames, in load order, relative to smalltalk/src of the stlive
repository; tools/server_src.py copies them into a release by this list) and the Smalltalk scripts of init, start
and run. Generated once from the Rust CLI's src/init.rs (0.10.0); now the source of truth,
edited by hand.
"
Class {
	#name : 'StlSources',
	#superclass : 'Object',
	#package : 'StLiveControl'
}

{ #category : 'sources' }
StlSources class >> fileNames [
	^ #( 'BaselineOfStLive/package.st' 'BaselineOfStLive/BaselineOfStLive.class.st' 'StLive/package.st' 'StLive/StLiveBackgroundErrorHandler.class.st' 'StLive/StLiveCommands.class.st' 'StLive/StLiveDescriber.class.st' 'StLive/StLiveErrorHandler.class.st' 'StLive/StLiveFailure.class.st' 'StLive/StLiveJob.class.st' 'StLive/StLiveJsonReader.class.st' 'StLive/StLiveServer.class.st' 'StLive/StLiveSession.class.st' 'StLive/StLiveRun.class.st' 'StLive/StLiveTranscriptTee.class.st' 'StLive/StLiveTranscriptProxy.class.st' 'StLive-Tests/package.st' 'StLive-Tests/StLiveTestCase.class.st' 'StLive-Tests/StLiveBaselinePackagesTest.class.st' 'StLive-Tests/StLiveBaselineShapeTest.class.st' 'StLive-Tests/StLiveBaselineVersionTest.class.st' 'StLive-Tests/StLiveChangeLogTest.class.st' 'StLive-Tests/StLiveClassLookupTest.class.st' 'StLive-Tests/StLiveCommandsHelpersTest.class.st' 'StLive-Tests/StLiveCommandsLineEndingsTest.class.st' 'StLive-Tests/StLiveCommentRecordingTest.class.st' 'StLive-Tests/StLiveCompileErrorTest.class.st' 'StLive-Tests/StLiveDescriberTest.class.st' 'StLive-Tests/StLiveServerTest.class.st' 'StLive-Tests/StLiveSourceNormalisationTest.class.st' 'StLive-Tests/StLiveSuggestionsTest.class.st' 'StLive-Tests/StLiveUndeclaredReferencesTest.class.st' )
]

{ #category : 'sources' }
StlSources class >> neojsonSt [
	"Pharo keeps line ends in literals as CR: back to LF."
	^ '[ Metacello new
	baseline: ''NeoJSON'';
	repository: ''github://svenvc/NeoJSON:v18/repository'';
	load: #( ''core'' ) ]
	on: Error
	do: [ :e | Stdio stdout nextPutAll: ''stlive: NeoJSON not loaded: '' , e messageText asString; lf; flush ].
Smalltalk snapshot: true andQuit: true.
' withUnixLineEndings
]

{ #category : 'sources' }
StlSources class >> prepareSt [
	"Pharo keeps line ends in literals as CR: back to LF."
	^ '| env src packagesFile |
env := OSEnvironment current.
src := (env at: ''STLIVE_SRC'') asFileReference.
Metacello new
	baseline: ''StLive'';
	repository: ''tonel://'' , src fullName;
	load.
(Smalltalk globals at: #StLiveServer) recordSystemPackages.
(Smalltalk globals at: #StLiveServer) installedHash: (OSEnvironment current at: ''STLIVE_SOURCES_HASH'' ifAbsent: [ nil ]).
packagesFile := (env at: ''STLIVE_PACKAGES_FILE'' ifAbsent: [ (src parent / ''system-packages.txt'') fullName ]) asFileReference.
packagesFile ensureDelete.
packagesFile writeStreamDo: [ :out |
	PackageOrganizer default packages do: [ :pk | out nextPutAll: pk name; lf ] ].
Smalltalk snapshot: true andQuit: true.
' withUnixLineEndings
]

{ #category : 'sources' }
StlSources class >> upgradeSt [
	"Pharo keeps line ends in literals as CR: back to LF."
	^ '| env hash current run code |
env := OSEnvironment current.
hash := env at: ''STLIVE_SOURCES_HASH'' ifAbsent: [ nil ].
current := (Smalltalk globals at: #StLiveServer ifAbsent: [ nil ]) ifNotNil: [ :c | (c respondsTo: #installedHash) ifTrue: [ c installedHash ] ].
(hash notNil and: [ hash ~= current and: [ (env at: ''STLIVE_SRC'' ifAbsent: [ nil ]) notNil ] ]) ifTrue: [
	[ Metacello new baseline: ''StLive''; repository: ''tonel://'' , (env at: ''STLIVE_SRC''); onConflictUseIncoming; load.
	(Smalltalk globals at: #StLiveServer) installedHash: hash ]
		on: Error
		do: [ :e | Stdio stdout nextPutAll: ''stlive: could not upgrade the server in this image: '' , e messageText asString; lf; flush ] ].
' withUnixLineEndings
]

{ #category : 'sources' }
StlSources class >> serveBodySt [
	"Pharo keeps line ends in literals as CR: back to LF."
	^ 'Stdio stdout nextPutAll: ''stlive: server starting''; lf; flush.
[ (Smalltalk globals at: #StLiveServer) startFromEnvironment ]
	on: Error
	do: [ :e |
		Stdio stdout nextPutAll: ''stlive: server did not start: '' , e class name , '': '' , e messageText asString; lf; flush.
		Smalltalk exitFailure ].
' withUnixLineEndings
]

{ #category : 'sources' }
StlSources class >> runBodySt [
	"Pharo keeps line ends in literals as CR: back to LF."
	^ 'run := Smalltalk globals at: #StLiveRun.
run beginIn: (env at: ''STLIVE_RUN_DIR'').
[ [
	| packages |
	packages := (STON fromString: (env at: ''STLIVE_RUN_PACKAGES'' ifAbsent: [ ''[]'' ])) asArray.
	(STON fromString: (env at: ''STLIVE_RUN_LOAD'' ifAbsent: [ ''[]'' ])) do: [ :dir | run loadTonelFrom: dir packages: packages ].
	(env at: ''STLIVE_RUN_PREPARE'' ifAbsent: [ nil ]) ifNotNil: [ :file | Smalltalk compiler evaluate: file asFileReference contents ].
	code := (env at: ''STLIVE_RUN_FILE'' ifAbsent: [ nil ])
		ifNotNil: [ :file | file asFileReference contents ]
		ifNil: [ env at: ''STLIVE_RUN_EXPR'' ].
	run result: (Smalltalk compiler evaluate: code) ]
	on: Error
	do: [ :e | run failed: e ] ] ensure: [ run finish ].
Smalltalk exit: 0.
' withUnixLineEndings
]
