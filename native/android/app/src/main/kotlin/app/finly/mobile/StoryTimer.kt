package app.finly.mobile

import android.content.Context
import android.view.accessibility.AccessibilityManager
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.MutableFloatState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.ensureActive

/**
 * The recap's and onboarding's clock, as StoryTimer.swift. Counted from frame times rather than a tween, so pausing keeps its
 * place and "remove animations" cannot race it to the end. Out of sight, it waits.
 */
@Composable
fun StoryTimer(fill: MutableFloatState, seconds: Double, running: Boolean, done: () -> Unit) {
    val owner = LocalLifecycleOwner.current
    val onDone by rememberUpdatedState(done)
    LaunchedEffect(fill, seconds, running, owner) {
        if (!running) return@LaunchedEffect
        owner.lifecycle.repeatOnLifecycle(Lifecycle.State.RESUMED) {
            if (fill.floatValue >= 1f) return@repeatOnLifecycle   // already played: coming back to the app is not a second finish
            var last = withFrameNanos { it }
            while (fill.floatValue < 1f) withFrameNanos { now ->
                fill.floatValue = (fill.floatValue + (minOf(0.25, (now - last) / 1e9) / seconds).toFloat()).coerceAtMost(1f)
                last = now
            }
            currentCoroutineContext().ensureActive()
            onDone()
        }
    }
}

/** With TalkBack on a timed card would cut the speech off, so it waits for the person. */
fun screenReaderOn(context: Context) = (context.getSystemService(Context.ACCESSIBILITY_SERVICE) as AccessibilityManager).isTouchExplorationEnabled

@Composable
fun StoryPauseButton(paused: Boolean, toggle: () -> Unit) {
    val label = stringResource(if (paused) R.string.story_resume else R.string.story_pause)
    Box(Modifier.size(48.dp).clickable(role = Role.Button, onClick = toggle).semantics { contentDescription = label }, contentAlignment = Alignment.Center) {
        Icon(if (paused) Icons.Filled.PlayArrow else Icons.Filled.Pause, null, Modifier.size(22.dp), tint = Jade.colors.ink)
    }
}
