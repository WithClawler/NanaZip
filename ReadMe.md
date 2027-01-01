# ![LalaZip](Assets/LalaZip/LalaZip.png) LalaZip (라라집)

LalaZip is a free and open source file archiver for Windows. It is an
unofficial fork of [NanaZip](https://github.com/M2Team/NanaZip) by M2-Team,
which is forked from [7-Zip](https://www.7-zip.org). It is not made, endorsed or
supported by the NanaZip or the 7-Zip project.

라라집은 [NanaZip](https://github.com/M2Team/NanaZip)을 바탕으로 만든 무료 오픈소스
압축 프로그램입니다. NanaZip이나 7-Zip 프로젝트와는 관계없는 비공식 포크입니다.

## Differences from NanaZip

- A toolbar with colored icons and labels, starting with "Extract".
- Options to open the folder and to close the window after extracting.
- A simpler list with more space between the rows.
- A lighter start without the Microsoft Store query for the sponsor edition.

## Installing

The `LalaZip` workflow makes an installer for x64, `LalaZip-x64`. Extract it and
run `Install.cmd`. It is signed with a certificate made for that build, so
Windows asks for administrator rights once per build to trust it. NanaZip can
stay installed next to it.

## Building

- `BuildAllTargets.cmd` builds everything, the same way as NanaZip does.
- `.github/workflows/LalaZip.yml` builds the x64 package, checks it on Windows,
  takes screenshots and compares the speed with another build.
- `.github/workflows/Store.yml` builds and checks the x64 and ARM64 bundle for the
  Microsoft Store. This one has no command line names such as `LalaZipC`, because
  the Store does not allow apps which are hidden from the start menu.
- `Assets/LalaZip/Generate.py` draws the icons again from the SVG files.

The project files keep the names from NanaZip, so its updates are easy to merge.

## Privacy

LalaZip collects nothing and does not connect to the internet. See
[Privacy.md](Privacy.md).

## License

See [License.md](License.md). The original documents of NanaZip are in the
[Documents](Documents) folder.
