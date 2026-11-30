package arrowflow.qa;

import android.graphics.Point;
import com.android.uiautomator.testrunner.UiAutomatorTestCase;

public class EdgeGestureTest extends UiAutomatorTestCase {
    public void testReturnToEdge() {
        Point[] path = {new Point(1, 610), new Point(145, 610), new Point(65, 610), new Point(2, 610)};
        assertTrue(getUiDevice().swipe(path, 18));
        System.out.println("ARROW_FLOW_EDGE_RETRACTED");
    }
}
