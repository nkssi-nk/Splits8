package com.nkssi.splits8.screens

import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Image
import com.nkssi.splits8.ui.press
import androidx.compose.ui.draw.clip
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.BiasAlignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import com.nkssi.splits8.R
import com.nkssi.splits8.Router
import com.nkssi.splits8.Scr
import com.nkssi.splits8.ui.C
import com.nkssi.splits8.ui.F
import com.nkssi.splits8.ui.FD
import com.nkssi.splits8.ui.T
import com.nkssi.splits8.ui.W600
import com.nkssi.splits8.ui.Wordmark
import com.nkssi.splits8.ui.YellowButton
import com.nkssi.splits8.ui.navBottom
import androidx.compose.ui.unit.sp
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.BlendMode
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.ImageShader
import androidx.compose.ui.graphics.ShaderBrush
import androidx.compose.ui.graphics.TileMode
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.res.imageResource
import kotlinx.coroutines.delay

/** 사진 초점 (CSS background-position center 30%) */
private val splashFocus = BiasAlignment(0f, -0.4f)

@Composable
private fun SplashPhoto() {
    Image(painterResource(R.drawable.splash), null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop, alignment = splashFocus)
}

/** 처음 화면 (아이폰 SplashView): 사진 + 8 RUNS · 8 STATIONS + 로고 + 설명 + 처음이에요 / 계정이 있어요 */
@Composable
fun SplashView() {
    Box(Modifier.fillMaxSize().background(Color.Black)) {
        SplashPhoto()
        Box(
            Modifier.fillMaxSize()
                .background(Brush.verticalGradient(0f to Color.Black.copy(alpha = 0.18f), 0.12f to Color.Transparent,   // 1.2.9: 노란 사진이라 위는 살짝만
                    0.45f to Color.Transparent, 0.78f to Color.Black.copy(alpha = 0.92f))),
        )
        Column(
            Modifier.align(Alignment.BottomStart).fillMaxWidth().padding(horizontal = 28.dp).padding(bottom = 30.dp + navBottom()),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            T("8 RUNS · 8 STATIONS", FD.te(11, W600, C.yellow, em = 0.28f), maxLines = 1)
            Wordmark(72f, whiteEight = true)   // 1.2.9: 흰 로고 (대표님 B안)
            T("Every run. Every station. Every second on your wrist.",
                FD.t(15, color = Color.White.copy(alpha = 0.78f)).copy(lineHeight = 21.75.sp), Modifier.widthIn(max = 300.dp))
            // 1.2.1: 처음 깐 사람 · 계정이 있는 사람을 첫 화면에서 바로 나눔 (같은 크기 버튼 두 개)
            YellowButton("I'm new here", Modifier.padding(top = 10.dp), tag = "splash.start") { Router.returning = false; Router.go(Scr.Ob1) }
            Box(
                Modifier.fillMaxWidth().height(54.dp).clip(RoundedCornerShape(16.dp)).background(Color.White.copy(alpha = 0.14f))
                    .press(tag = "splash.signin") { Router.toAuth(Scr.Splash, "signin") },
                contentAlignment = Alignment.Center,
            ) { T("I have an account", FD.t(17, W600), maxLines = 1) }
        }
    }
}

/** 앱 켤 때 로고 (1.2.9: 인스타 아웃트로와 같은 모양 — 검정 + 지글거리는 질감 + 가는 줄무늬 + 가운데 SPLITS8, 0.75초) */
@Composable
fun LaunchLogo(modifier: Modifier = Modifier) {
    // 로고가 한 번 깜빡 켜짐
    var a by remember { mutableStateOf(0f) }
    LaunchedEffect(Unit) {
        a = 1f; delay(120); a = 0f; delay(70); a = 1f
    }
    val shown by animateFloatAsState(a, tween(if (a > 0f) 120 else 50), label = "logo")
    Box(modifier.fillMaxSize().background(Color(0xFF0A0A0B)), contentAlignment = Alignment.Center) {
        Image(painterResource(R.drawable.launch_bg), null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
        LaunchGrain()
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(14.dp),
            modifier = Modifier.alpha(shown)) {
            T("HYROX SPLIT TRACKER", FD.te(11, W600, Color(0xFF8C8C8C), em = 0.32f), maxLines = 1)
            Wordmark(56f)
        }
    }
}

/** 필름 질감: 흰 점 타일을 1/12초마다 다른 자리로 옮겨 지글거리게 */
@Composable
private fun LaunchGrain() {
    val bm = ImageBitmap.imageResource(R.drawable.launch_grain)
    val brush = remember(bm) { ShaderBrush(ImageShader(bm, TileMode.Repeated, TileMode.Repeated)) }
    var k by remember { mutableStateOf(0) }
    LaunchedEffect(Unit) { while (true) { delay(83); k++ } }
    Box(Modifier.fillMaxSize().alpha(0.55f).drawBehind {
        val dx = ((k * 73) % 256).toFloat()
        val dy = ((k * 151) % 256).toFloat()
        translate(-dx, -dy) {
            drawRect(brush, size = Size(size.width + 256f, size.height + 256f), blendMode = BlendMode.Screen)
        }
    })
}
