# Written by packaging/homebrew-formula.sh when v0.5.0 was released. Do not edit.
class Noc < Formula
  desc "Registry and control plane for coding-agent conversations"
  homepage "https://github.com/ahparikh/noc"
  version "0.5.0"

  on_macos do
    on_arm do
      url "https://github.com/ahparikh/noc/releases/download/v0.5.0/noc-darwin-arm64"
      sha256 "d30e1a57233958f086e96c39c085bab87224d543977650a960baea211dd88410"
    end
    on_intel do
      url "https://github.com/ahparikh/noc/releases/download/v0.5.0/noc-darwin-amd64"
      sha256 "fb7101072c363e51232ebb771ccdede927133ced2a5da255cc52688c6745bdab"
    end
  end

  on_linux do
    on_arm do
      url "https://github.com/ahparikh/noc/releases/download/v0.5.0/noc-linux-arm64"
      sha256 "b5a2b7e89183c4900878890afff9bd9e4056338ed00234e003eeb61cc46534ad"
    end
    on_intel do
      url "https://github.com/ahparikh/noc/releases/download/v0.5.0/noc-linux-amd64"
      sha256 "18755038f8002084d0ff3573962c61433f8fa596ac35624cee5d897220adcfb7"
    end
  end

  def install
    bin.install Dir["noc-*"].first => "noc"
  end

  def caveats
    <<~EOS
      Set noc up once:
        noc setup          # install the Claude Code and Codex hook handlers
        noc server --bg    # start the registry server
        noc doctor

      After an upgrade, restart the server:
        noc server restart

      The Zellij sidebar is set up once, in your own Zellij configuration,
      and loads its plugin by URL from the same release:
        https://github.com/ahparikh/noc/releases/download/v0.5.0/zellij-noc.wasm
      See https://github.com/ahparikh/noc#zellij-sidebar
    EOS
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/noc version")
  end
end
