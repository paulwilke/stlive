"
stl ctl status | stop: the control image itself. Not a command of the work images and not listed in the help;
install.sh, build-image.sh and the tests use it.

	stl ctl status    pid, port, Pharo version, uptime, requests and active connections of the control image
	stl ctl stop      quit the control image after this answer (the next command starts a new one)
"
Class {
	#name : 'StlCmdCtl',
	#superclass : 'StlCommand',
	#package : 'StLiveControl'
}

{ #category : 'registry' }
StlCmdCtl class >> paths [
	^ #( 'ctl' )
]

{ #category : 'running' }
StlCmdCtl >> run [
	| sub connection |
	connection := cli connection.
	sub := args next.
	args done.
	sub = 'status' ifTrue: [
		connection outLine: (StlJson bytes: (OrderedDictionary new at: 'ok' put: true; at: 'result' put: cli control status; yourself)).
		^ connection exit: 0 ].
	sub = 'stop' ifTrue: [
		connection outLine: '{"ok":true,"result":{"stopping":true}}' asByteArray.
		connection exit: 0.
		^ cli control quitSoon ].
	^ StlError usage: 'ctl status|stop'
]
