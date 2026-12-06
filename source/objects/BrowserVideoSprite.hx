package objects;

#if BROWSER_BUILD
import flixel.FlxBasic;
import js.Browser;
import js.html.ButtonElement;
import js.html.Element;
import js.html.Event;
import js.html.VideoElement;

class BrowserVideoSprite extends FlxBasic
{
	static inline final SKIP_HOLD_SECONDS = 2.0;

	public var finishCallback:Void->Void;
	public var onSkip:Void->Void;

	final source:String;
	final host:Element;
	final overlay:Element;
	final video:VideoElement;
	final playButton:ButtonElement;
	final skipProgress:Null<Element>;
	var started = false;
	var disposed = false;
	var holdingTime = 0.0;

	public function new(source:String, midSong:Bool, canSkip:Bool, loop:Bool)
	{
		super();
		this.source = source;

		var document = Browser.document;
		host = document.getElementById('openfl-content') ?? document.body;
		overlay = document.createDivElement();
		overlay.style.cssText = 'position:fixed;z-index:10;pointer-events:none;overflow:hidden;';
		if (!midSong) overlay.style.backgroundColor = 'black';

		video = document.createVideoElement();
		video.setAttribute('playsinline', '');
		video.setAttribute('aria-label', 'Cutscene');
		video.preload = 'none';
		video.loop = loop;
		video.style.cssText = 'width:100%;height:100%;object-fit:contain;display:block;';
		video.onended = _ -> finish(false);
		video.onerror = _ -> fail(video.error);
		overlay.appendChild(video);

		playButton = document.createButtonElement();
		playButton.type = 'button';
		playButton.textContent = 'Play video';
		playButton.style.cssText = 'position:absolute;bottom:16px;left:16px;pointer-events:auto;font:inherit;padding:8px 14px;';
		playButton.hidden = true;
		playButton.onclick = _ -> playMedia();
		overlay.appendChild(playButton);

		skipProgress = canSkip ? document.createDivElement() : null;
		if (skipProgress != null)
		{
			var ringMask = 'radial-gradient(circle closest-side,transparent 58%,black 60%,black 97%,transparent 100%)';
			skipProgress.style.cssText = 'position:absolute;right:32px;bottom:28px;width:60px;height:60px;'
				+ 'mask-image:$ringMask;-webkit-mask-image:$ringMask;';
			skipProgress.setAttribute('aria-hidden', 'true');
			skipProgress.hidden = true;
			overlay.appendChild(skipProgress);
		}
	}

	public function play():Void
	{
		if (disposed || started) return;
		started = true;
		host.appendChild(overlay);
		fitToGame();
		Browser.window.addEventListener('resize', fitToGame);
		Browser.document.addEventListener('fullscreenchange', fitToGame);
		updateVolume();
		video.src = source;
		playMedia();
	}

	function playMedia():Void
	{
		video.play().then(_ -> {
			playButton.hidden = true;
			return null;
		}).catchError((error:Dynamic) -> {
			if (!disposed && !overlay.hidden)
			{
				if (error.name == 'NotAllowedError') playButton.hidden = false;
				else if (error.name != 'AbortError') fail(error);
			}
			return null;
		});
	}

	public function setRate(rate:Float):Void
		video.playbackRate = rate;

	public function pause():Void
	{
		if (!started || disposed) return;
		overlay.hidden = true;
		holdingTime = 0;
		if (skipProgress != null) skipProgress.hidden = true;
		video.pause();
	}

	public function resume():Void
	{
		if (!started || disposed) return;
		overlay.hidden = false;
		playMedia();
	}

	override public function update(elapsed:Float):Void
	{
		super.update(elapsed);
		if (!started || disposed || overlay.hidden) return;
		updateVolume();
		if (skipProgress != null)
		{
			holdingTime = FlxG.keys.pressed.ENTER ? holdingTime + elapsed : 0;
			skipProgress.hidden = holdingTime <= 0;
			if (holdingTime >= SKIP_HOLD_SECONDS)
				finish(true);
			else if (holdingTime > 0)
			{
				var progress = holdingTime / SKIP_HOLD_SECONDS * 100;
				skipProgress.style.background = 'conic-gradient(rgba(255,255,255,0.65) $progress%, transparent 0)';
			}
		}
	}

	function fitToGame(?event:Event):Void
	{
		var target = host.querySelector('canvas') ?? host;
		var bounds = target.getBoundingClientRect();
		overlay.style.left = bounds.left + 'px';
		overlay.style.top = bounds.top + 'px';
		overlay.style.width = bounds.width + 'px';
		overlay.style.height = bounds.height + 'px';
	}

	function updateVolume():Void
	{
		video.muted = FlxG.sound.muted;
		video.volume = FlxG.sound.volume;
	}

	function fail(error:Dynamic):Void
	{
		if (disposed) return;
		Browser.console.warn('Could not play cutscene:', source, error);
		finish(false);
	}

	function finish(skipped:Bool):Void
	{
		if (disposed) return;
		var callback = skipped && onSkip != null ? onSkip : finishCallback;
		destroy();
		if (callback != null) callback();
	}

	override public function destroy():Void
	{
		if (disposed) return;
		disposed = true;
		kill();
		video.onended = null;
		video.onerror = null;
		video.pause();
		video.removeAttribute('src');
		video.load();
		Browser.window.removeEventListener('resize', fitToGame);
		Browser.document.removeEventListener('fullscreenchange', fitToGame);
		overlay.remove();
		finishCallback = null;
		onSkip = null;
		super.destroy();
	}
}
#end
