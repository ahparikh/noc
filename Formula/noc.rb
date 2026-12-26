# Written by packaging/homebrew-formula.sh when v0.6.2 was released. Do not edit.
class Noc < Formula
  desc "Registry and control plane for coding-agent conversations"
  homepage "https://github.com/ahparikh/noc"
  version "0.6.2"

  on_macos do
    on_arm do
      url "https://github.com/ahparikh/noc/releases/download/v0.6.2/noc-darwin-arm64"
      sha256 "b65f9acf1e3dec69eb72dbf9a547d239cb27df402362db74499b46ec796bb1a3"
    end
    on_intel do
      url "https://github.com/ahparikh/noc/releases/download/v0.6.2/noc-darwin-amd64"
      sha256 "7a09a23950dcc487150a352bef0bcdc719be2638fa02d91e4d12dee35890eb83"
    end
  end

  on_linux do
    on_arm do
      url "https://github.com/ahparikh/noc/releases/download/v0.6.2/noc-linux-arm64"
      sha256 "30f1992d8cc40091598d145d8bec6c7c62846ad7ecc7664c98d0c2a8aae94912"
    end
    on_intel do
      url "https://github.com/ahparikh/noc/releases/download/v0.6.2/noc-linux-amd64"
      sha256 "23fd7ace25870965ec8aadba279b3de6df9a1468b17099add1cafa17c927afae"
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
