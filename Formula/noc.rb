# Written by packaging/homebrew-formula.sh when v0.6.2 was released. Do not edit.
class Noc < Formula
  desc "Registry and control plane for coding-agent conversations"
  homepage "https://github.com/ahparikh/noc"
  version "0.6.2"

  on_macos do
    on_arm do
      url "https://github.com/ahparikh/noc/releases/download/v0.6.2/noc-darwin-arm64"
      sha256 "cc90872bc4397a3bb2a644bc544e40bb18c2d131fbc38b70cc9dba297557be4f"
    end
    on_intel do
      url "https://github.com/ahparikh/noc/releases/download/v0.6.2/noc-darwin-amd64"
      sha256 "d83cf895e4198a8b5ef1dcc786fe303015439ac7980327ed0989951a6bdb5fa7"
    end
  end

  on_linux do
    on_arm do
      url "https://github.com/ahparikh/noc/releases/download/v0.6.2/noc-linux-arm64"
      sha256 "d99313765b149565e2e0ca2402335295764ab51db68fbc9c6987f9e7410d6c22"
    end
    on_intel do
      url "https://github.com/ahparikh/noc/releases/download/v0.6.2/noc-linux-amd64"
      sha256 "80ca788c2be3a5f7b64c11d2e8b793889d169e97e4f372fd509c99e0db2e4cf9"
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
        https://github.com/ahparikh/noc/releases/download/v0.6.2/zellij-noc.wasm
      See https://github.com/ahparikh/noc#zellij-sidebar
    EOS
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/noc version")
  end
end
