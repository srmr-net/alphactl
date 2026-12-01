package version

const API = 1

// Version is set at build time with -ldflags "-X alphactl/internal/version.Version=...".
var Version = "dev"

type Info struct {
	Version string `json:"version"`
	API     int    `json:"api"`
}

func Current() Info {
	return Info{Version: Version, API: API}
}
