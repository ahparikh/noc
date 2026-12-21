# Written by packaging/homebrew-formula.sh when v0.5.2 was released. Do not edit.
class Noc < Formula
  desc "Registry and control plane for coding-agent conversations"
  homepage "https://github.com/ahparikh/noc"
  version "0.5.2"

  on_macos do
    on_arm do
      url "https://github.com/ahparikh/noc/releases/download/v0.5.2/noc-darwin-arm64"
      sha256 "7aee996704fee58f3d18cad64ee86fbf078ef12b88e70bd368b777acd78716fa"
    end
    on_intel do
      url "https://github.com/ahparikh/noc/releases/download/v0.5.2/noc-darwin-amd64"
      sha256 "ec3492978b971689a6878d54f6a086da357230f50fbae476ef94727079127f77"
    end
  end

  on_linux do
    on_arm do
      url "https://github.com/ahparikh/noc/releases/download/v0.5.2/noc-linux-arm64"
      sha256 "54232273a8e6959d6feebc38d9fd7e334d64dcab838c6781cd747b141dde61c3"
    end
    on_intel do
      url "https://github.com/ahparikh/noc/releases/download/v0.5.2/noc-linux-amd64"
      sha256 "7b6f14ed9ac08bfb835b6d5f68a4325b4ad20175c6e8049ddac4e8bdd0236b61"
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
        https://github.com/ahparikh/noc/releases/download/v0.5.2/zellij-noc.wasm
      See https://github.com/ahparikh/noc#zellij-sidebar
    EOS
  end

  test do
    assert_match version.to_s, shell_output("#{bin}/noc version")
  end
end
