"
The existing stlive protocol, unchanged: one JSON line per fresh loopback connection, one JSON line back.
Failures are StlErrors whose messages carry the OS error the way Rust's std::io::Error displays it
('Connection refused (os error 61)'); StlCli>>rustTransportError:... words them as main::try_call does.
"
Class {
	#name : 'StlWire',
	#superclass : 'Object',
	#package : 'StLiveControl'
}

{ #category : 'sending' }
StlWire class >> send: aByteArray toPort: aPort timeout: seconds [
	"main::try_call on the wire: answer everything the work image sent until it closed (read_to_end), its final LF
	included (serde_json parses it: its error positions count it). unreachable (exit 3) and connection_lost (exit 3) carry the OS error text as their message; timeout
	(exit 5), empty_response (exit 4). A cut-off answer is returned as it is: parsing it fails as in Rust."
	| socket stream answer |
	socket := Socket newTCP.
	[ socket connectTo: #[ 127 0 0 1 ] port: aPort waitForConnectionFor: 3 ]
		on: Error
		do: [ :e |
			| text |
			text := (e isKindOf: ConnectionTimedOut)
				ifTrue: [ 'connection timed out' ]
				ifFalse: [ self osErrorText: socket socketError ].
			socket destroy.
			^ StlError code: 'unreachable' message: text exit: 3 ].
	stream := SocketStream on: socket.
	stream binary; timeout: seconds; autoFlush: false.
	[ [ stream nextPutAll: aByteArray; nextPut: 10; flush ]
		on: Error
		do: [ :e | ^ StlError code: 'connection_lost' message: 'Write failed: ' , (self osErrorText: socket socketError) exit: 3 ].
	[ answer := stream upToEnd ]
		on: NetworkError
		do: [ :e |
			(e isKindOf: ConnectionTimedOut) ifTrue: [
				^ StlError code: 'timeout' message: 'no answer from the work image within ' , seconds printString , ' s' exit: 5 ].
			^ StlError
				code: 'connection_lost'
				message: 'Connection lost while waiting for the response: ' , (self osErrorText: socket socketError)
				exit: 3 ].
	"SocketStream ends quietly on a reset; read_to_end reports it (ECONNRESET), whatever was read before. The socket
	plugin records the reset only when it came before any data: otherwise it is still pending on the descriptor.
	On Linux the plugin's recv takes the reset off the descriptor without recording it; the TCP state still tells."
	((self isResetError: socket socketError) or: [ (self isResetError: (self pendingError: socket)) or: [ self wasReset: socket ] ]) ifTrue: [
		^ StlError
			code: 'connection_lost'
			message: 'Connection lost while waiting for the response: ' , (self osErrorText: self econnreset)
			exit: 3 ] ]
		ensure: [ [ stream close ] on: Error do: [ :e | nil ] ].
	answer := answer asByteArray.
	answer isEmpty ifTrue: [ ^ StlError code: 'empty_response' message: 'the work image closed the connection without an answer' exit: 4 ].
	"As Rust's read_to_end: everything up to the end; an answer cut off fails to parse (bad_response)."
	^ answer
]

{ #category : 'errors' }
StlWire class >> isResetError: anErrno [
	"ECONNRESET; other errors after a read are not looked at."
	^ anErrno = self econnreset
]

{ #category : 'errors' }
StlWire class >> osErrorText: anErrno [
	"Display of std::io::Error::from_raw_os_error: strerror text and ' (os error N)'."
	| n |
	n := (anErrno isInteger and: [ anErrno > 0 ])
		ifTrue: [ anErrno ]
		ifFalse: [ OSPlatform current isMacOS ifTrue: [ 61 ] ifFalse: [ 111 ] ].
	^ ([ self strerror: n ] on: Error do: [ :e | 'Unknown error' ]) , ' (os error ' , n printString , ')'
]

{ #category : 'errors' }
StlWire class >> econnreset [
	^ OSPlatform current isMacOS ifTrue: [ 54 ] ifFalse: [ 104 ]
]

{ #category : 'errors' }
StlWire class >> descriptorOf: aSocket [
	"The socket's file descriptor, nil when it cannot be read. It is the first field of the unix socket plugin's
	private socket struct, whose address follows sessionID and socketType in the handle."
	| handle address fd |
	^ [ handle := aSocket socketHandle.
	handle size = 16 ifFalse: [ ^ nil ].
	address := ExternalAddress new.
	1 to: 8 do: [ :k | address at: k put: (handle at: 8 + k) ].
	address isNull ifTrue: [ ^ nil ].
	fd := address signedLongAt: 1.
	fd > 2 ifTrue: [ fd ] ifFalse: [ nil ] ]
		on: Error
		do: [ :e | nil ]
]

{ #category : 'errors' }
StlWire class >> wasReset: aSocket [
	"Linux: did the connection end with a reset? After the peer's FIN the socket is in CLOSE_WAIT (8), after a reset
	in CLOSE (7): the first byte of getsockopt(IPPROTO_TCP, TCP_INFO), tcpi_state. Always false elsewhere."
	| fd value length |
	OSPlatform current isLinux ifFalse: [ ^ false ].
	fd := (self descriptorOf: aSocket) ifNil: [ ^ false ].
	^ [ value := ByteArray new: 256.
	length := ByteArray new: 4.
	length unsignedLongAt: 1 put: 256.
	(self getsockopt: fd level: 6 name: 11 value: value length: length) = 0 and: [ (value at: 1) = 7 ] ]
		on: Error
		do: [ :e | false ]
]

{ #category : 'errors' }
StlWire class >> pendingError: aSocket [
	"getsockopt(SO_ERROR) of the socket's descriptor, 0 when it cannot be read."
	| fd value length |
	^ [ fd := (self descriptorOf: aSocket) ifNil: [ ^ 0 ].
	value := ByteArray new: 4.
	length := ByteArray new: 4.
	length unsignedLongAt: 1 put: 4.
	(OSPlatform current isMacOS
		ifTrue: [ self getsockopt: fd level: 16rFFFF name: 16r1007 value: value length: length ]
		ifFalse: [ self getsockopt: fd level: 1 name: 4 value: value length: length ]) = 0
		ifTrue: [ value signedLongAt: 1 ]
		ifFalse: [ 0 ] ]
		on: Error
		do: [ :e | 0 ]
]

{ #category : 'errors' }
StlWire class >> getsockopt: fd level: level name: name value: value length: length [
	^ self ffiCall: #( int getsockopt ( int fd , int level , int name , ByteArray value , ByteArray length ) ) library: LibC
]

{ #category : 'errors' }
StlWire class >> strerror: anInteger [
	^ self ffiCall: #( String strerror ( int anInteger ) ) library: LibC
]
