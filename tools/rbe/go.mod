module github.com/define-lang/define/tools/rbe

go 1.27.5

require (
	cloud.google.com/go/longrunning v1.5.0
	github.com/bazelbuild/remote-apis v0.0.0-20261207155247-78a9395b6530
	github.com/define-lang/define/tools/processtree v0.0.0-00010101000000-000000000000
	golang.org/x/sys v0.51.0
	google.golang.org/genproto/googleapis/bytestream v0.0.0-20261208174415-ec42e8b014cb
	google.golang.org/genproto/googleapis/rpc v0.0.0-20261208174415-ec42e8b014cb
	google.golang.org/grpc v1.85.1
	google.golang.org/protobuf v1.36.12
)

require (
	golang.org/x/net v0.61.0 // indirect
	golang.org/x/text v0.43.0 // indirect
	google.golang.org/genproto/googleapis/api v0.0.0-20261012220534-4341edf3f941 // indirect
)

replace github.com/define-lang/define/tools/processtree => ../processtree
