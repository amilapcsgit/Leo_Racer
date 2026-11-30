from pathlib import Path
import hashlib,json,sys,zipfile,urllib.request,shutil
from tempfile import TemporaryDirectory

ROOT=Path(__file__).resolve().parents[1]
def restore(archive, output, lock):
    output.mkdir(parents=True, exist_ok=True)
    with zipfile.ZipFile(archive) as package:
        for relative, expected in lock["files"].items():
            destination=output/relative
            destination.parent.mkdir(parents=True,exist_ok=True)
            with package.open(lock["prefix"]+relative) as source, destination.with_suffix(destination.suffix+".part").open("wb") as target:
                digest=hashlib.sha256()
                for chunk in iter(lambda: source.read(1024*1024), b""):
                    digest.update(chunk)
                    target.write(chunk)
            if digest.hexdigest()!=expected:
                raise ValueError("Unexpected track bytes: "+relative)
            destination.with_suffix(destination.suffix+".part").replace(destination)

if __name__=="__main__":
    lock=json.loads((ROOT/"content/releases/2.8.2-tracks.lock.json").read_text())
    output=Path(sys.argv[1])
    if len(sys.argv)>2:
        restore(Path(sys.argv[2]),output,lock)
    else:
        (ROOT/"build").mkdir(exist_ok=True)
        with TemporaryDirectory(dir=ROOT/"build") as scratch:
            archive=Path(scratch)/"release.zip"
            with urllib.request.urlopen(lock["url"],timeout=120) as response, archive.open("wb") as stream:
                shutil.copyfileobj(response,stream)
            restore(archive,output,lock)
