package main

import (
	"bytes"
	"encoding/json"
	"flag"
	"fmt"
	"io"
	"net/http"
	"os"
	"strconv"

	"alphactl/internal/hardware"
	"alphactl/internal/ipc"
	"alphactl/internal/version"
)

func runArgs(args []string, stdout, stderr io.Writer) error {
	fs := flag.NewFlagSet("alphactl", flag.ContinueOnError)
	fs.SetOutput(stderr)
	socket := fs.String("socket", ipc.DefaultSocket, "daemon Unix socket")
	asJSON := fs.Bool("json", false, "output JSON")
	showVersion := fs.Bool("version", false, "print version and exit")
	fs.Usage = func() {
		fmt.Fprintln(fs.Output(), "Usage: alphactl [--socket PATH] [--json] [--version] version | status | led <all|zone00|zone01> <RRGGBB> | brightness <0-15> | hdmi <gpu|input|toggle>")
		fs.PrintDefaults()
	}
	if err := fs.Parse(args); err != nil {
		return err
	}
	a := fs.Args()
	if *showVersion || (len(a) == 1 && a[0] == "version") {
		if *showVersion && len(a) != 0 {
			fs.Usage()
			return fmt.Errorf("invalid command or arguments")
		}
		info := version.Current()
		if *asJSON {
			return json.NewEncoder(stdout).Encode(info)
		}
		_, err := fmt.Fprintf(stdout, "alphactl %s (api %d)\n", info.Version, info.API)
		return err
	}
	if len(a) == 0 {
		fs.Usage()
		return fmt.Errorf("command required")
	}
	method, path := http.MethodPost, ""
	var c ipc.Command
	switch {
	case a[0] == "status" && len(a) == 1:
		method, path = http.MethodGet, "status"
	case a[0] == "led" && len(a) == 3:
		if a[1] != "all" && a[1] != "zone00" && a[1] != "zone01" {
			return fmt.Errorf("invalid zone")
		}
		if _, err := hardware.EncodeColor(a[2]); err != nil {
			return err
		}
		path, c.Zone, c.Color = "led", a[1], a[2]
	case a[0] == "brightness" && len(a) == 2:
		n, err := strconv.Atoi(a[1])
		if err != nil || n < 0 || n > 15 {
			return fmt.Errorf("brightness must be 0-15")
		}
		path, c.Value = "brightness", &n
	case a[0] == "hdmi" && len(a) == 2:
		if a[1] != "gpu" && a[1] != "input" && a[1] != "toggle" {
			return fmt.Errorf("HDMI source must be gpu, input, or toggle")
		}
		path, c.Source = "hdmi", a[1]
	default:
		fs.Usage()
		return fmt.Errorf("invalid command or arguments")
	}
	b, err := json.Marshal(c)
	if err != nil {
		return err
	}
	req, err := http.NewRequest(method, "http://localhost/v1/"+path, bytes.NewReader(b))
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", "application/json")
	client := ipc.Client(*socket)
	defer client.CloseIdleConnections()
	resp, err := client.Do(req)
	if err != nil {
		return fmt.Errorf("connect to alphactld at %s (check alphactld.socket and group membership): %w", *socket, err)
	}
	defer resp.Body.Close()
	data, err := io.ReadAll(io.LimitReader(resp.Body, 65536))
	if err != nil {
		return err
	}
	if resp.StatusCode != 200 {
		return fmt.Errorf("daemon: %s", bytes.TrimSpace(data))
	}
	if *asJSON {
		_, err = stdout.Write(data)
		return err
	}
	if path == "status" {
		var s hardware.Status
		if err := json.Unmarshal(data, &s); err != nil {
			return err
		}
		_, err = fmt.Fprintf(stdout, "HDMI: %s (cable: %s)\nBrightness: %d/%d\nzone00: %s\nzone01: %s\n", s.Source, s.Cable, s.Brightness, s.MaxBrightness, s.Zones["zone00"], s.Zones["zone01"])
		return err
	}
	_, err = fmt.Fprintln(stdout, "OK")
	return err
}

func main() {
	if err := runArgs(os.Args[1:], os.Stdout, os.Stderr); err != nil {
		fmt.Fprintln(os.Stderr, "alphactl:", err)
		os.Exit(1)
	}
}
