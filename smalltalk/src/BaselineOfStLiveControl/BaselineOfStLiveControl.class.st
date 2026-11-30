Class {
	#name : 'BaselineOfStLiveControl',
	#superclass : 'BaselineOf',
	#package : 'BaselineOfStLiveControl'
}

{ #category : 'baselines' }
BaselineOfStLiveControl >> baseline: spec [
	<baseline>
	spec for: #common do: [
		spec package: 'StLiveControl'.
		spec package: 'StLiveControl-Tests' with: [ spec requires: #('StLiveControl') ].
		spec group: 'default' with: #('StLiveControl').
		spec group: 'Tests' with: #('StLiveControl' 'StLiveControl-Tests') ]
]
