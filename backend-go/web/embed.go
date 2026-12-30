package web

import (
	"embed"
	"io/fs"
)

//go:embed static templates
var embeddedFS embed.FS

func StaticFS() fs.FS {
	sub, err := fs.Sub(embeddedFS, "static")
	if err != nil {
		panic("web: cannot sub static fs: " + err.Error())
	}
	return sub
}

func IndexHTML() []byte {
	b, err := embeddedFS.ReadFile("templates/index.html")
	if err != nil {
		panic("web: cannot read index.html: " + err.Error())
	}
	return b
}

func ReferenceJSON() []byte {
	b, err := embeddedFS.ReadFile("templates/reference.json")
	if err != nil {
		panic("web: cannot read reference.json: " + err.Error())
	}
	return b
}
